import test from 'node:test';
import assert from 'node:assert/strict';
import { compareSnapshots, validateSnapshot, prepareRun } from './schema-baseline.mjs';
import { mkdtemp, writeFile, readFile, rm, mkdir, link } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { tmpdir } from 'node:os';
import { pathToFileURL } from 'node:url';
import { auditBootstrapSql } from './audit-bootstrap.mjs';

const table = {kind:'table',name:'users',definition:{rls:true,force_rls:false}};
test('snapshot comparison ignores JSON key order and object order',()=>{
  const fn={kind:'function',name:'f()',definition:{config:['search_path=public, pg_temp']}};
  assert.equal(compareSnapshots([table,fn],[fn,{...table,definition:{force_rls:false,rls:true}}]).matches,true);
});
test('snapshot comparison surfaces weakened RLS and unexpected grants',()=>{
  const result=compareSnapshots([table],[{...table,definition:{rls:false,force_rls:false}},{kind:'table_grant',name:'users.anon',definition:{select:true}}]);
  assert.equal(result.matches,false);
  assert.deepEqual(result.changed.map(row=>row.key),['table:users']);
  assert.deepEqual(result.extra,['table_grant:users.anon']);
});
test('snapshot comparison reports missing security objects',()=>{
  const guard={kind:'trigger',name:'users.guard',definition:{enabled:'O'}};
  assert.deepEqual(compareSnapshots([table,guard],[table]).missing,['trigger:users.guard']);
});
test('malformed, empty and duplicate snapshots cannot pass comparison',()=>{
  for (const value of [[],{},[null],[{kind:'table',name:'users'}],[table,table],[{...table,name:' '}],[{...table,kind:'unexpected'}]]) assert.throws(()=>validateSnapshot(value));
});
test('metadata exports with snapshot or objects wrappers are accepted',()=>{
  assert.equal(compareSnapshots({objects:[table]},{snapshot:[table]}).matches,true);
  assert.equal(compareSnapshots([table],[{snapshot:[table]}]).matches,true);
});

test('failed hosted input invalidates a previous successful report without replacing snapshots',async t=>{
  const dir=await mkdtemp(join(tmpdir(),'bloodonor-baseline-input-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const output=join(dir,'out');await mkdir(output);
  await writeFile(join(output,'expected-current.json'),'preserved');
  const input=join(dir,'input.json');
  for (const payload of [null,'not-json','[]','[{"kind":"unknown","name":"x","definition":{}}]']) {
    await writeFile(join(output,'comparison.json'),JSON.stringify({hosted:{status:'COMPARED'}}));
    const path=payload===null?join(dir,'missing.json'):input;
    if(payload!==null)await writeFile(path,payload);
    await assert.rejects(prepareRun(output,path));
    assert.equal(JSON.parse(await readFile(join(output,'comparison.json'),'utf8')).hosted.status,'FAILED');
    assert.equal(await readFile(join(output,'expected-current.json'),'utf8'),'preserved');
  }
});

test('hosted input cannot alias a generated output, including hardlinks',async t=>{
  const dir=await mkdtemp(join(tmpdir(),'bloodonor-baseline-alias-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const input=join(dir,'comparison.json');const content=JSON.stringify({snapshot:[table]});
  await writeFile(input,content);
  await assert.rejects(prepareRun(dir,input),/alias/);
  assert.equal(await readFile(input,'utf8'),content);
  if(process.platform==='win32') await assert.rejects(prepareRun(dir,join(dir,'COMPARISON.JSON')),/alias/);
  const otherInput=join(dir,'external.json');await writeFile(otherInput,content);
  await link(otherInput,join(dir,'expected-current.json'));
  await assert.rejects(prepareRun(dir,otherInput),/alias/);
  assert.equal(await readFile(otherInput,'utf8'),content);
});

test('valid hosted metadata is loaded before outputs are regenerated',async t=>{
  const dir=await mkdtemp(join(tmpdir(),'bloodonor-baseline-export-'));
  t.after(()=>rm(dir,{recursive:true,force:true}));
  const input=join(dir,'hosted.json');await writeFile(input,JSON.stringify([{snapshot:[table]}]));
  const run=await prepareRun(join(dir,'out'),input);
  assert.deepEqual(run.hosted,[table]);
  assert.equal(JSON.parse(await readFile(join(run.output,'comparison.json'),'utf8')).hosted.status,'IN_PROGRESS');
});

test('hosted comparison cannot write sensitive metadata into the checkout',async()=>{
  await assert.rejects(prepareRun(process.cwd(),'external-metadata.json'),/private directory outside/);
  await assert.rejects(prepareRun(join(process.cwd(),'docs','audit','baselines'),'external-metadata.json'),/private directory outside/);
});

test('catalog captures public views, security options and grants without source or rows',async()=>{
  const {PGlite}=await import(pathToFileURL(resolve('node_modules/@electric-sql/pglite/dist/index.js')).href);
  const db=new PGlite();
  try {
    await db.exec(auditBootstrapSql);
    await db.exec("CREATE TABLE public.fixture(id integer); CREATE VIEW public.exposed AS SELECT id FROM public.fixture; CREATE MATERIALIZED VIEW public.cached AS SELECT id FROM public.fixture;");
    const sql=await readFile('supabase/tests/schema-snapshot.sql','utf8');
    const before=(await db.query(sql)).rows[0].snapshot;
    assert.ok(before.some(row=>row.kind==='view'&&row.name==='exposed'));
    assert.ok(before.some(row=>row.kind==='materialized_view'&&row.name==='cached'));
    assert.ok(before.some(row=>row.kind==='table_grant'&&row.name==='exposed.anon'));
    const definition=before.find(row=>row.kind==='view'&&row.name==='exposed.definition').definition;
    assert.equal(typeof definition.body_hash,'string');
    assert.equal(JSON.stringify(definition).includes('SELECT'),false);
    await db.exec('ALTER VIEW public.exposed SET (security_invoker=true)');
    const after=(await db.query(sql)).rows[0].snapshot;
    assert.deepEqual(compareSnapshots(before,after).changed.map(row=>row.key),['view:exposed.definition']);
  } finally {await db.close();}
});
