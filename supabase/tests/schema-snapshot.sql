-- READ-ONLY CATALOG QUERY. Fetches no application rows, secrets or function bodies.
-- Scope: public application objects excluding extension-owned objects.
-- Execute with a catalog-readable administrative connection, then export the
-- snapshot JSON. This is evidence for review, not a backup or migration repair.
WITH app_tables AS (
  SELECT c.* FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='public' AND c.relkind IN ('r','p','v','m')
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_class'::regclass AND d.objid=c.oid AND d.deptype='e')
), app_functions AS (
  SELECT p.* FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
  WHERE n.nspname='public' AND p.prokind='f'
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e')
), app_enums AS (
  SELECT t.* FROM pg_type t JOIN pg_namespace n ON n.oid=t.typnamespace
  WHERE n.nspname='public' AND t.typtype='e'
    AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid='pg_type'::regclass AND d.objid=t.oid AND d.deptype='e')
), objects AS (
  SELECT CASE c.relkind WHEN 'v' THEN 'view' WHEN 'm' THEN 'materialized_view' ELSE 'table' END AS kind, c.relname::text AS name,
    jsonb_build_object('rls',c.relrowsecurity,'force_rls',c.relforcerowsecurity,'replica_identity',c.relreplident) AS definition
  FROM app_tables c
  UNION ALL
  SELECT CASE c.relkind WHEN 'v' THEN 'view' ELSE 'materialized_view' END, c.relname||'.definition',
    jsonb_build_object('options',c.reloptions,'body_hash',md5(trim(regexp_replace(pg_get_viewdef(c.oid),'[[:space:]]+',' ','g'))))
  FROM app_tables c WHERE c.relkind IN ('v','m')
  UNION ALL
  SELECT 'column', c.relname||'.'||a.attname,
    jsonb_build_object('position',a.attnum,'type',format_type(a.atttypid,a.atttypmod),'not_null',a.attnotnull,
      'default',pg_get_expr(ad.adbin,ad.adrelid),'identity',a.attidentity,'generated',a.attgenerated)
  FROM app_tables c JOIN pg_attribute a ON a.attrelid=c.oid
  LEFT JOIN pg_attrdef ad ON ad.adrelid=c.oid AND ad.adnum=a.attnum
  WHERE a.attnum>0 AND NOT a.attisdropped
  UNION ALL
  SELECT 'constraint', c.relname||'.'||con.conname,
    jsonb_build_object('type',con.contype,'definition',pg_get_constraintdef(con.oid),'validated',con.convalidated,'deferrable',con.condeferrable)
  FROM app_tables c JOIN pg_constraint con ON con.conrelid=c.oid
  UNION ALL
  SELECT 'index', c.relname||'.'||idx.relname,
    jsonb_build_object('definition',pg_get_indexdef(i.indexrelid),'valid',i.indisvalid,'unique',i.indisunique)
  FROM app_tables c JOIN pg_index i ON i.indrelid=c.oid JOIN pg_class idx ON idx.oid=i.indexrelid
  UNION ALL
  SELECT 'enum', t.typname::text, jsonb_build_object('labels',jsonb_agg(e.enumlabel ORDER BY e.enumsortorder))
  FROM app_enums t JOIN pg_enum e ON e.enumtypid=t.oid GROUP BY t.typname
  UNION ALL
  SELECT 'policy', p.tablename||'.'||p.policyname,
    jsonb_build_object('roles',p.roles,'command',p.cmd,'permissive',p.permissive,'using',p.qual,'check',p.with_check)
  FROM pg_policies p JOIN app_tables c ON c.relname=p.tablename WHERE p.schemaname='public'
  UNION ALL
  SELECT 'trigger', c.relname||'.'||t.tgname,
    jsonb_build_object('definition',pg_get_triggerdef(t.oid),'enabled',t.tgenabled)
  FROM app_tables c JOIN pg_trigger t ON t.tgrelid=c.oid WHERE NOT t.tgisinternal
  UNION ALL
  SELECT 'function', p.proname||'('||pg_get_function_identity_arguments(p.oid)||')',
    jsonb_build_object('arguments',pg_get_function_arguments(p.oid),'returns',pg_get_function_result(p.oid),
      'language',l.lanname,'definer',p.prosecdef,'strict',p.proisstrict,'volatility',p.provolatile,
      'config',p.proconfig,'owner',pg_get_userbyid(p.proowner),
      'body_hash',md5(trim(regexp_replace(p.prosrc,'[[:space:]]+',' ','g'))))
  FROM app_functions p JOIN pg_language l ON l.oid=p.prolang
  UNION ALL
  SELECT 'table_grant', c.relname||'.'||roles.role_name,
    jsonb_build_object('select',has_table_privilege(roles.role_name,c.oid,'SELECT'),
      'insert',has_table_privilege(roles.role_name,c.oid,'INSERT'),
      'update',has_table_privilege(roles.role_name,c.oid,'UPDATE'),
      'delete',has_table_privilege(roles.role_name,c.oid,'DELETE'),
      'truncate',has_table_privilege(roles.role_name,c.oid,'TRUNCATE'),
      'references',has_table_privilege(roles.role_name,c.oid,'REFERENCES'),
      'trigger',has_table_privilege(roles.role_name,c.oid,'TRIGGER'))
  FROM app_tables c CROSS JOIN (VALUES('anon'),('authenticated'),('service_role')) AS roles(role_name)
  UNION ALL
  SELECT 'function_grant',p.proname||'('||pg_get_function_identity_arguments(p.oid)||').' ||roles.role_name,
    jsonb_build_object('execute',has_function_privilege(roles.role_name,p.oid,'EXECUTE'))
  FROM app_functions p CROSS JOIN (VALUES('anon'),('authenticated'),('service_role')) AS roles(role_name)
  UNION ALL
  SELECT 'schema_grant','public.'||roles.role_name,
    jsonb_build_object('usage',has_schema_privilege(roles.role_name,'public','USAGE'),
      'create',has_schema_privilege(roles.role_name,'public','CREATE'))
  FROM (VALUES('anon'),('authenticated'),('service_role')) AS roles(role_name)
  UNION ALL
  SELECT 'publication', p.pubname||'.'||p.tablename,
    jsonb_build_object('schema',p.schemaname)
  FROM pg_publication_tables p JOIN app_tables c ON c.relname=p.tablename WHERE p.schemaname='public'
)
SELECT COALESCE(jsonb_agg(jsonb_build_object('kind',kind,'name',name,'definition',definition) ORDER BY kind,name),'[]'::jsonb) AS snapshot
FROM objects;
