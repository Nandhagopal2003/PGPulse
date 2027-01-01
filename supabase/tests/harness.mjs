// Throwaway Postgres with stand-ins for the parts Supabase provides.
import { PGlite } from '@electric-sql/pglite'
import fs from 'node:fs'
export async function open(dir){
  const db = new PGlite()
  await db.exec(`create role anon; create role authenticated; create role service_role bypassrls;
  create schema auth; grant usage on schema auth to anon, authenticated, service_role;
  create table auth.users(id uuid primary key default gen_random_uuid(), email text, email_confirmed_at timestamptz default now(), raw_user_meta_data jsonb default '{}');
  create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.uid',true),'')::uuid $$;
  grant usage on schema public to anon, authenticated, service_role;
  alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
  alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
  create publication supabase_realtime;
  create schema cron; create table cron.jobs(name text, s text, c text); create table cron.job_run_details(end_time timestamptz);
  create function cron.schedule(a text,b text,c text) returns int language sql as $$ insert into cron.jobs values(a,b,c); select 1 $$;
  create schema net; create table net.calls(url text, headers jsonb, body jsonb);
  create function net.http_post(url text, headers jsonb, body jsonb) returns int language sql as $$ insert into net.calls values(url,headers,body); select 1 $$;
  create schema vault; create table vault.decrypted_secrets(name text, decrypted_secret text);
  create schema storage; grant usage on schema storage to authenticated; create table storage.buckets(id text, name text, public bool, file_size_limit bigint, allowed_mime_types text[]);
  create table storage.objects(bucket_id text, name text); alter table storage.objects enable row level security; grant all on storage.objects to authenticated;
  create function storage.foldername(n text) returns text[] language sql immutable as $$ select (string_to_array(n,'/'))[1:array_length(string_to_array(n,'/'),1)-1] $$;`)
  for (const f of fs.readdirSync(dir).filter(f=>f.endsWith('.sql')).sort()) {
    const sql = fs.readFileSync(dir+'/'+f,'utf8').replace(/^create extension .*$/gm,'')
    try { await db.exec(sql) } catch(e) { console.log('MIGRATION FAILED', f, e.message, e.position? sql.slice(Math.max(0,e.position-150),+e.position+80):'', e.where||''); process.exit(1) }
  }
  return db
}
