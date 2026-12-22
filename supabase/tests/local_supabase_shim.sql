-- Local/CI stand-in for the parts of a Supabase project that are managed by the
-- platform rather than by migrations: the auth schema, the storage schema and
-- the anon/authenticated roles.
--
-- It exists so `supabase/migrations` can be applied and exercised against a
-- plain PostgreSQL server in CI. Never run it against a real Supabase project.

create schema if not exists extensions;

-- A Supabase project ships pgcrypto. A bare PostgreSQL without contrib may not,
-- so fall back to same-signature stubs and say so loudly: hashes produced by the
-- stubs are NOT bcrypt and must never reach a real database.
do $$
begin
  begin
    create extension if not exists pgcrypto with schema extensions;
  exception when others then
    raise notice 'pgcrypto unavailable: installing test-only crypt()/gen_salt() stubs';
    execute $ddl$
      create or replace function extensions.gen_salt(prefix text)
      returns text language sql volatile
      as $fn$ select md5(random()::text) $fn$;
      -- crypt(password, salt) hashes; crypt(password, hash) re-derives the same
      -- hash, which is the property the tests rely on.
      create or replace function extensions.crypt(password text, salt text)
      returns text language sql immutable
      as $fn$
        select case
          when position('$' in salt) > 0
            then split_part(salt, '$', 1) || '$' || md5(split_part(salt, '$', 1) || password)
          else salt || '$' || md5(salt || password)
        end
      $fn$;
    $ddl$;
  end;
end;
$$;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin noinherit;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin noinherit;
  end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then
    create role service_role nologin noinherit bypassrls;
  end if;
end;
$$;

create schema if not exists auth;
create schema if not exists storage;

create table if not exists auth.users (
  instance_id         uuid,
  id                  uuid primary key default gen_random_uuid(),
  aud                 varchar(255),
  role                varchar(255),
  email               varchar(255),
  encrypted_password  varchar(255),
  email_confirmed_at  timestamptz,
  created_at          timestamptz default now(),
  updated_at          timestamptz default now(),
  raw_app_meta_data   jsonb,
  raw_user_meta_data  jsonb
);

create unique index if not exists users_email_lower_key on auth.users (lower(email));

create table if not exists auth.identities (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references auth.users (id) on delete cascade,
  provider_id      text not null,
  provider         text not null,
  identity_data    jsonb not null,
  last_sign_in_at  timestamptz,
  created_at       timestamptz default now(),
  updated_at       timestamptz default now(),
  unique (provider_id, provider)
);

-- Supabase reads the caller from the request JWT; the tests set the same claim.
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

create or replace function auth.role()
returns text
language sql
stable
as $$
  select coalesce(nullif(current_setting('request.jwt.claim.role', true), ''), 'anon');
$$;

create table if not exists storage.buckets (
  id         text primary key,
  name       text not null,
  public     boolean default false,
  created_at timestamptz default now()
);

create table if not exists storage.objects (
  id         uuid primary key default gen_random_uuid(),
  bucket_id  text references storage.buckets (id),
  name       text,
  owner      uuid,
  created_at timestamptz default now()
);

alter table storage.objects enable row level security;

-- Supabase grants the API roles table access and lets RLS do the filtering.
grant usage on schema public, auth, storage to anon, authenticated, service_role;
grant select on auth.users, auth.identities to service_role;
grant all on all tables in schema public to authenticated, service_role;
grant all on all tables in schema storage to authenticated, service_role;
grant execute on all functions in schema public to authenticated, service_role;
grant execute on all functions in schema auth to authenticated, service_role;

alter default privileges in schema public grant all on tables to authenticated, service_role;
alter default privileges in schema public grant execute on functions to authenticated, service_role;
