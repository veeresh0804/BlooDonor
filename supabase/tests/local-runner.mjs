// Disposable PostgreSQL/WASM QA only, NOT full Supabase migration validation.
// Install outside this repo: npm install --prefix <temp> --ignore-scripts @electric-sql/pglite@0.5.16
// Run: node supabase/tests/local-runner.mjs <absolute-path-to-pglite/dist/index.js>
import { readFile, readdir } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import { auditBootstrapSql, coreMigrationSql } from './audit-bootstrap.mjs';
const modulePath = process.argv[2];
if (!modulePath) throw new Error('Pass the temporary installed PGlite dist/index.js path');
const { PGlite } = await import(pathToFileURL(resolve(modulePath)).href);
const db = new PGlite(); // No data directory: private in-memory instance, no remote connection.
const removed = [];
try {
  console.log('ENGINE', (await db.query('SELECT version() AS version')).rows[0].version);
  await db.exec(auditBootstrapSql);
  for (const file of (await readdir('supabase/migrations')).filter(x=>x.endsWith('.sql')).sort()) {
    let sql = await readFile(`supabase/migrations/${file}`,'utf8');
    sql = coreMigrationSql(sql,file,removed);
    await db.exec(sql);
    console.log(`CORE_SQL_APPLIED ${file}`);
  }
  // Check actual installed objects rather than counting CREATE statements.
  // 009 and 011 intentionally overlap on uniqueness; 011 must not duplicate it.
  const inspectObjects = async () => {
    const triggers = (await db.query(`
      SELECT p.proname AS name, count(*)::integer AS count
      FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid
      JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE NOT t.tgisinternal AND n.nspname='public'
        AND p.proname IN ('blood_request_auto_fulfill','notify_request_resolved','handle_new_blood_request','sync_donor_profile_points')
      GROUP BY p.proname ORDER BY p.proname
    `)).rows;
    const expected = ['blood_request_auto_fulfill','notify_request_resolved','handle_new_blood_request','sync_donor_profile_points'];
    for (const name of expected) {
      if (triggers.find(row => row.name === name)?.count !== 1) throw new Error(`Expected one trigger invoking ${name}`);
    }
    const unique = (await db.query(`
      SELECT count(*)::integer AS count FROM pg_index i
      JOIN pg_attribute a ON a.attrelid=i.indrelid AND a.attnum=ANY(i.indkey)
      WHERE i.indrelid='public.hospitals'::regclass AND i.indisunique AND i.indisvalid
        AND i.indnatts=1 AND i.indpred IS NULL AND a.attname='user_id'
    `)).rows[0].count;
    if (unique !== 1) throw new Error('Expected one complete UNIQUE(hospitals.user_id) index');
    const body = (await db.query("SELECT pg_get_functiondef('public.handle_new_blood_request()'::regprocedure) AS body")).rows[0].body;
    if (/patient_story|distance_km|hospital_name|cooldown_days_remaining/.test(body)) throw new Error('Sensitive or unnecessary content remains in trigger HTTP bodies');
    return { triggers, hospitalUserUniqueIndexes: unique, triggerPayload: 'identifiers only' };
  };
  await inspectObjects();
  await db.exec(await readFile('supabase/migrations/011_request_lifecycle.sql','utf8'));
  console.log('MIGRATION_011_REPLAY_OBJECT_CHECKS_PASSED', JSON.stringify(await inspectObjects()));
  let assertions = await readFile('supabase/tests/adversarial.sql','utf8');
  assertions = assertions.replace(/^\\.*$/gm,'');
  // PGlite's sole in-memory database is postgres. No external URL can be passed.
  assertions = assertions.replace("current_database() <> 'bloodonor_audit_test'", "current_database() <> 'postgres'");
  await db.exec(assertions);
  const remaining = await db.query('SELECT count(*)::integer AS count FROM public.users');
  if (remaining.rows[0].count !== 0) throw new Error('Fixture rollback failed');
  console.log('ADVERSARIAL_CORE_ASSERTIONS_PASSED');
  console.log('SQL_ASSERTION_COUNTS', JSON.stringify({
    allowedOrInvariant: (assertions.match(/SELECT pg_temp\.assert_true\(/g) ?? []).length,
    denied: (assertions.match(/SELECT pg_temp\.expect_denied\(/g) ?? []).length,
    catalogChecks: 6,
  }));
  console.log(JSON.stringify({ limitations: ['No PostGIS/pg_trgm/pg_net/Vault extension validation', 'Auth functions use injected test claims, not JWT verification', 'HTTP stub returns zero; no provider calls', 'Empty Vault fixture; no secret validation', 'No PostgREST, Realtime, concurrency or hosted environment validation', 'Default public grants modeled explicitly'], removedExtensionDeclarations: removed }, null, 2));
} finally { await db.close(); }
