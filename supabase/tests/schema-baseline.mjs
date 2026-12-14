// Generates only local core-schema evidence; never accepts a database URL.
import { readFile, readdir, mkdir, writeFile, realpath, stat, lstat } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { resolve, join, dirname, basename, relative, isAbsolute, sep } from 'node:path';
import { parseArgs } from 'node:util';
import { createHash } from 'node:crypto';
import { auditBootstrapSql, coreMigrationSql } from './audit-bootstrap.mjs';

export function validateSnapshot(input) {
  // SQL editors commonly export a one-row result as [{snapshot:[...]}].
  const unwrapped = Array.isArray(input) && input.length === 1 && Array.isArray(input[0]?.snapshot) ? input[0].snapshot : input;
  const objects = Array.isArray(unwrapped) ? unwrapped : unwrapped?.objects ?? unwrapped?.snapshot;
  if (!Array.isArray(objects) || objects.length === 0) throw new Error('Expected nonempty snapshot array or {objects}/{snapshot} export');
  const seen = new Set();
  for (const row of objects) {
    const kinds = ['table','view','materialized_view','column','constraint','index','enum','policy','trigger','function','table_grant','function_grant','schema_grant','publication'];
    if (!row || !kinds.includes(row.kind) || typeof row.name !== 'string' || !row.name.trim() || !row.definition || typeof row.definition !== 'object' || Array.isArray(row.definition)) throw new Error('Invalid schema object');
    const key = `${row.kind}:${row.name}`;
    if (seen.has(key)) throw new Error(`Duplicate schema key: ${key}`);
    seen.add(key);
  }
  return objects;
}

const canonical = value => {
  if (Array.isArray(value)) return value.map(canonical);
  if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(key => [key, canonical(value[key])]));
  return value;
};

export function compareSnapshots(expectedInput, actualInput) {
  const expected = new Map(validateSnapshot(expectedInput).map(row => [`${row.kind}:${row.name}`, row]));
  const actual = new Map(validateSnapshot(actualInput).map(row => [`${row.kind}:${row.name}`, row]));
  const missing = [], extra = [], changed = [];
  for (const [key, row] of expected) {
    if (!actual.has(key)) missing.push(key);
    else if (JSON.stringify(canonical(row.definition)) !== JSON.stringify(canonical(actual.get(key).definition))) changed.push({key, expected:row.definition, actual:actual.get(key).definition});
  }
  for (const key of actual.keys()) if (!expected.has(key)) extra.push(key);
  return { matches: missing.length === 0 && extra.length === 0 && changed.length === 0, missing:missing.sort(), extra:extra.sort(), changed:changed.sort((a,b)=>a.key.localeCompare(b.key)) };
}

async function pathIdentity(path) {
  let value;
  try {value = await realpath(path);} catch (error) {
    if (error.code !== 'ENOENT') throw error;
    value = join(await pathIdentity(dirname(path)),basename(path));
  }
  return process.platform === 'win32' ? value.toLowerCase() : value;
}

const failureReport = () => ({hosted:{status:'FAILED',reason:'This attempt failed; prior comparison results are invalid. No migration repair or deployment is authorized.'}});

export async function prepareRun(outputPath, hostedPath) {
  const output = resolve(outputPath);
  if (hostedPath) {
    const location = relative(await pathIdentity(process.cwd()), await pathIdentity(output));
    if (location === '' || (location !== '..' && !location.startsWith(`..${sep}`) && !isAbsolute(location))) {
      throw new Error('Hosted comparisons require --out to a private directory outside the checkout; schema metadata may contain sensitive literals');
    }
  }
  const outputs = ['expected-001-008.json','expected-current.json','comparison.json'].map(file=>join(output,file));
  // Validate aliases before writing anything, including the invalidation report.
  const input = hostedPath ? resolve(hostedPath) : null;
  const inputIdentity = input ? await pathIdentity(input) : null;
  const inputStat = input ? await stat(input).catch(error=>{if(error.code==='ENOENT') return null;throw error;}) : null;
  for (const target of outputs) {
    const targetStat = await lstat(target).catch(error=>{if(error.code==='ENOENT') return null;throw error;});
    if (targetStat?.isSymbolicLink()) throw new Error('Refusing to write through a linked output file');
    if (input && ((await pathIdentity(target)) === inputIdentity || (inputStat && targetStat && inputStat.ino !== 0 && inputStat.dev === targetStat.dev && inputStat.ino === targetStat.ino))) throw new Error('Hosted input must not alias any generated output file');
  }
  await mkdir(output,{recursive:true});
  await writeFile(join(output,'comparison.json'),JSON.stringify({hosted:{status:'IN_PROGRESS',reason:'Previous comparison invalidated; generation is not complete.'}},null,2)+'\n');
  try {
    const hosted = input ? validateSnapshot(JSON.parse(await readFile(input,'utf8'))) : null;
    return {output,hosted};
  } catch (error) {
    await writeFile(join(output,'comparison.json'),JSON.stringify(failureReport(),null,2)+'\n');
    throw error;
  }
}

async function main() {
  const {values,positionals} = parseArgs({allowPositionals:true, options:{hosted:{type:'string'},out:{type:'string',default:'docs/audit/baselines'},help:{type:'boolean'}}});
  if (values.help) {
    console.log('node supabase/tests/schema-baseline.mjs <pglite-module> [--out directory] [--hosted metadata-export.json]');
    return;
  }
  if (positionals.length !== 1) throw new Error('Provide the installed local PGlite module path');
  const {output,hosted} = await prepareRun(values.out,values.hosted);
  let db;
  try {
    const {PGlite} = await import(pathToFileURL(resolve(positionals[0])).href);
    db = new PGlite();
    await db.exec(auditBootstrapSql);
    const sql = await readFile('supabase/tests/schema-snapshot.sql','utf8');
    const files = (await readdir('supabase/migrations')).filter(file => file.endsWith('.sql')).sort();
    const removed = [];
    let baseline;
    for (const file of files) {
      await db.exec(coreMigrationSql(await readFile(join('supabase/migrations',file),'utf8'),file,removed));
      if (file.startsWith('008_')) baseline = validateSnapshot((await db.query(sql)).rows[0].snapshot);
    }
    if (!baseline) throw new Error('008 baseline was not captured');
    const current = validateSnapshot((await db.query(sql)).rows[0].snapshot);
    if (!compareSnapshots(current,(await db.query(sql)).rows[0].snapshot).matches) throw new Error('Catalog snapshot is not repeatable');
    const limitations = ['Core PostgreSQL18 model only; hosted PostgreSQL17 syntax/extension differences need review',
      'Auth/Vault/HTTP are local stubs; role/default grants are modeled',
      'No application rows, secrets, function/view source, extension-managed objects, Auth/Storage schema, procedures, sequences, domains/composite types, default-ACL inventory, column grants, role memberships or backups are captured',
      'Function/view bodies are whitespace-normalized hashes, not a semantic diff; formatting/comments may cause differences',
      'Matching metadata does not authorize migration repair or establish runtime/JWT/concurrency/production safety'];
    const engine = (await db.query('SELECT version() AS version')).rows[0].version;
    for (const [name,objects] of [['expected-001-008',baseline],['expected-current',current]]) {
      await writeFile(join(output,`${name}.json`),JSON.stringify({source:'local-modeled-core',engine,limitations,objects},null,2)+'\n');
    }
    const manifest = [];
    for (const file of files) manifest.push({file,sha256:createHash('sha256').update(await readFile(join('supabase/migrations',file))).digest('hex')});
    const localDiff = compareSnapshots(baseline,current);
    const report = {engine,migrations:manifest,removedExtensionDeclarations:removed,limitations,
      baselineObjects:baseline.length,currentObjects:current.length,
      localChanges:{missing:localDiff.missing,extra:localDiff.extra,changed:localDiff.changed.map(row => row.key)},
      hosted:{status:'NOT_COMPARED',reason:'No metadata export supplied'}};
    if (hosted) {
      report.hosted = {status:'COMPARED',against001to008:compareSnapshots(baseline,hosted),againstCurrent:compareSnapshots(current,hosted)};
    }
    await writeFile(join(output,'comparison.json'),JSON.stringify(report,null,2)+'\n');
    console.log(JSON.stringify({output,baselineObjects:baseline.length,currentObjects:current.length,localChanges:{missing:localDiff.missing.length,extra:localDiff.extra.length,changed:localDiff.changed.length},hostedStatus:report.hosted.status}));
  } catch (error) {
    await writeFile(join(output,'comparison.json'),JSON.stringify(failureReport(),null,2)+'\n');
    throw error;
  } finally {await db?.close();}
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main().catch(error => {console.error(error.message);process.exitCode=1;});
}
