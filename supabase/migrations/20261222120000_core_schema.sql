-- CSOP core schema
--
-- Reconstructed from the queries the two frontends actually issue:
--   customer-portal/src/api/{auth,tickets,messages,attachments}.ts
--   support-workspace/src/app/core/services/{ticket,conversation,attachment,supabase}.service.ts
--
-- Tables: profiles, support_requests, ticket_messages, ticket_attachments.
-- Column names and nullability follow the columns those files select and insert,
-- so PostgREST embeds such as `profiles:author_id ( full_name, role )` resolve.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- profiles: one row per authenticated user, carrying the app role.
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  email       text,
  full_name   text,
  role        text not null default 'customer'
                check (role in ('customer', 'agent', 'manager')),
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index if not exists profiles_role_idx on public.profiles (role);

-- ---------------------------------------------------------------------------
-- support_requests: the ticket itself.
-- ---------------------------------------------------------------------------
create table if not exists public.support_requests (
  id               uuid primary key default gen_random_uuid(),
  customer_id      uuid not null references public.profiles (id) on delete cascade,
  assigned_to      uuid references public.profiles (id) on delete set null,
  title            text not null check (length(btrim(title)) between 1 and 200),
  description      text not null check (length(btrim(description)) > 0),
  category         text not null,
  priority         text not null default 'medium'
                     check (priority in ('low', 'medium', 'high', 'urgent')),
  status           text not null default 'open'
                     check (status in ('open', 'in_progress', 'resolved')),
  resolution_note  text,
  manager_rating   smallint check (manager_rating between 1 and 5),
  manager_feedback text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  -- a resolved ticket always carries a closing summary; the workspace modal enforces it in the UI
  constraint resolved_requires_note
    check (status <> 'resolved' or (resolution_note is not null and length(btrim(resolution_note)) > 0))
);

create index if not exists support_requests_customer_idx on public.support_requests (customer_id, created_at desc);
create index if not exists support_requests_status_idx   on public.support_requests (status);
create index if not exists support_requests_assignee_idx on public.support_requests (assigned_to);
create index if not exists support_requests_queue_idx    on public.support_requests (created_at desc);

-- ---------------------------------------------------------------------------
-- ticket_messages: public replies (is_internal = false) and staff-only notes.
-- author_id is nullable so deleting a staff account keeps the audit trail.
-- ---------------------------------------------------------------------------
create table if not exists public.ticket_messages (
  id           uuid primary key default gen_random_uuid(),
  ticket_id    uuid not null references public.support_requests (id) on delete cascade,
  author_id    uuid references public.profiles (id) on delete set null,
  body         text not null check (length(btrim(body)) > 0),
  is_internal  boolean not null default false,
  created_at   timestamptz not null default now()
);

create index if not exists ticket_messages_ticket_idx on public.ticket_messages (ticket_id, created_at);

-- ---------------------------------------------------------------------------
-- ticket_attachments: metadata for objects in the `attachments` storage bucket.
-- file_path is "<ticket_id>/<timestamp>_<name>", as built by both uploaders.
-- ---------------------------------------------------------------------------
create table if not exists public.ticket_attachments (
  id           uuid primary key default gen_random_uuid(),
  ticket_id    uuid not null references public.support_requests (id) on delete cascade,
  uploaded_by  uuid references public.profiles (id) on delete set null,
  file_path    text not null,
  file_name    text not null,
  file_size    bigint not null check (file_size >= 0),
  file_type    text not null default 'application/octet-stream',
  created_at   timestamptz not null default now()
);

create index if not exists ticket_attachments_ticket_idx on public.ticket_attachments (ticket_id, created_at desc);

-- ---------------------------------------------------------------------------
-- updated_at maintenance
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists support_requests_set_updated_at on public.support_requests;
create trigger support_requests_set_updated_at
  before update on public.support_requests
  for each row execute function public.set_updated_at();

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- profile bootstrap: every auth user gets a profile row. Default role is
-- customer; staff rows are created by the manager RPCs in the next migration.
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, full_name, role)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name', split_part(coalesce(new.email, ''), '@', 1)),
    'customer'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_auth_user();
