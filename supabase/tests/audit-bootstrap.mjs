// Models missing Supabase services for private, in-memory PGlite tests only.
// No connection string, credentials, user data or network delivery is accepted.
export const auditBootstrapSql = `
  CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role BYPASSRLS;
  CREATE SCHEMA auth; CREATE SCHEMA vault; CREATE SCHEMA net;
  CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT COALESCE(NULLIF(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;
  CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT (auth.jwt()->>'sub')::uuid $$;
  CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$ SELECT auth.jwt()->>'role' $$;
  CREATE TABLE vault.decrypted_secrets(name text, decrypted_secret text);
  CREATE FUNCTION net.http_post(url text, body jsonb DEFAULT '{}'::jsonb, params jsonb DEFAULT '{}'::jsonb, headers jsonb DEFAULT '{}'::jsonb, timeout_milliseconds integer DEFAULT 1000) RETURNS bigint LANGUAGE sql AS $$ SELECT 0::bigint $$;
  GRANT USAGE ON SCHEMA public,auth TO anon,authenticated,service_role;
  GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA auth TO anon,authenticated,service_role;
  ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO anon,authenticated,service_role;
  ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO anon,authenticated,service_role;
`;

export function coreMigrationSql(sql, file, removed = []) {
  return sql.replace(/^CREATE EXTENSION IF NOT EXISTS (postgis|pg_trgm|pg_net|supabase_vault);\r?$/gm, line => {
    removed.push(`${file}: ${line.trimEnd()}`);
    return '-- unavailable extension declaration removed by isolated QA runner';
  });
}
