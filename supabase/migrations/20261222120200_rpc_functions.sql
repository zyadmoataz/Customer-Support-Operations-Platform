-- CSOP role-checked RPCs
--
-- Every function the frontends call by name:
--   register_customer   customer-portal/src/api/auth.ts
--   reopen_ticket       customer-portal/src/api/tickets.ts
--   create_staff_agent  support-workspace/src/app/core/services/supabase.service.ts
--   update_staff_agent  support-workspace/src/app/core/services/supabase.service.ts
--   toggle_agent_status support-workspace/src/app/core/services/ticket.service.ts
--   delete_staff_agent  support-workspace/src/app/core/services/ticket.service.ts
--   get_agents_overview support-workspace/src/app/core/services/ticket.service.ts
--
-- Argument names match the objects the apps pass, so PostgREST resolves them.
-- All of them are SECURITY DEFINER: the caller never gets direct write access to
-- auth.users or to other people's rows.

-- ---------------------------------------------------------------------------
-- shared helpers
-- ---------------------------------------------------------------------------
create or replace function public.assert_manager(caller text)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_manager() then
    raise exception '% is restricted to an active operations manager', caller
      using errcode = '42501';
  end if;
end;
$$;

create or replace function public.assert_valid_email(candidate text)
returns text
language plpgsql
immutable
as $$
begin
  if candidate is null or candidate !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'A valid email address is required' using errcode = '22023';
  end if;
  return lower(btrim(candidate));
end;
$$;

create or replace function public.assert_valid_password(candidate text)
returns text
language plpgsql
immutable
as $$
begin
  if candidate is null or length(candidate) < 8 then
    raise exception 'Password must be at least 8 characters' using errcode = '22023';
  end if;
  return candidate;
end;
$$;

-- Creates the auth user row plus its email identity, the way Supabase's own
-- signup does. The profile row is created by the auth trigger.
create or replace function public.create_auth_user(
  user_email text,
  user_password text,
  user_full_name text
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions, auth
as $$
declare
  new_id uuid := gen_random_uuid();
  clean_email text := public.assert_valid_email(user_email);
  clean_password text := public.assert_valid_password(user_password);
begin
  if exists (select 1 from auth.users u where lower(u.email) = clean_email) then
    raise exception 'An account already exists for %', clean_email using errcode = '23505';
  end if;

  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, created_at, updated_at,
    raw_app_meta_data, raw_user_meta_data
  ) values (
    '00000000-0000-0000-0000-000000000000',
    new_id,
    'authenticated',
    'authenticated',
    clean_email,
    crypt(clean_password, gen_salt('bf')),
    now(), now(), now(),
    jsonb_build_object('provider', 'email', 'providers', jsonb_build_array('email')),
    jsonb_build_object('full_name', nullif(btrim(coalesce(user_full_name, '')), ''))
  );

  insert into auth.identities (
    id, user_id, provider_id, provider, identity_data,
    last_sign_in_at, created_at, updated_at
  ) values (
    gen_random_uuid(),
    new_id,
    new_id::text,
    'email',
    jsonb_build_object('sub', new_id::text, 'email', clean_email),
    now(), now(), now()
  );

  return new_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- customer self-service signup (callable before login)
-- ---------------------------------------------------------------------------
create or replace function public.register_customer(
  customer_email text,
  customer_password text,
  customer_name text
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  new_id uuid;
begin
  new_id := public.create_auth_user(customer_email, customer_password, customer_name);

  -- The auth trigger already inserted the profile; normalise it here so the role
  -- is guaranteed even on a database restored without that trigger.
  insert into public.profiles (id, email, full_name, role)
  values (
    new_id,
    public.assert_valid_email(customer_email),
    nullif(btrim(coalesce(customer_name, '')), ''),
    'customer'
  )
  on conflict (id) do update
    set role = 'customer',
        email = excluded.email,
        full_name = coalesce(excluded.full_name, public.profiles.full_name);

  return new_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- customer reopens a resolved ticket
-- ---------------------------------------------------------------------------
create or replace function public.reopen_ticket(target_ticket_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  affected integer;
begin
  update public.support_requests
     set status = 'open',
         assigned_to = null,
         resolution_note = null,
         updated_at = now()
   where id = target_ticket_id
     and customer_id = auth.uid()
     and status = 'resolved';

  get diagnostics affected = row_count;

  if affected = 0 then
    raise exception 'Only your own resolved tickets can be reopened' using errcode = '42501';
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- manager: staff lifecycle
-- ---------------------------------------------------------------------------
create or replace function public.create_staff_agent(
  agent_email text,
  agent_password text,
  agent_name text
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  new_id uuid;
begin
  perform public.assert_manager('create_staff_agent');

  new_id := public.create_auth_user(agent_email, agent_password, agent_name);

  update public.profiles
     set role = 'agent',
         full_name = coalesce(nullif(btrim(coalesce(agent_name, '')), ''), full_name),
         is_active = true
   where id = new_id;

  return new_id;
end;
$$;

create or replace function public.update_staff_agent(
  target_user_id uuid,
  new_email text,
  new_name text,
  new_password text
)
returns void
language plpgsql
security definer
set search_path = public, extensions, auth
as $$
declare
  clean_email text;
begin
  perform public.assert_manager('update_staff_agent');

  if not exists (select 1 from public.profiles p where p.id = target_user_id) then
    raise exception 'No such staff account' using errcode = 'P0002';
  end if;

  clean_email := public.assert_valid_email(new_email);

  if exists (
    select 1 from auth.users u
    where lower(u.email) = clean_email and u.id <> target_user_id
  ) then
    raise exception 'Another account already uses %', clean_email using errcode = '23505';
  end if;

  update auth.users
     set email = clean_email,
         updated_at = now(),
         encrypted_password = case
           when new_password is null or btrim(new_password) = '' then encrypted_password
           else crypt(public.assert_valid_password(new_password), gen_salt('bf'))
         end
   where id = target_user_id;

  update auth.identities
     set identity_data = jsonb_set(identity_data, '{email}', to_jsonb(clean_email)),
         provider_id = clean_email,
         updated_at = now()
   where user_id = target_user_id and provider = 'email';

  update public.profiles
     set email = clean_email,
         full_name = coalesce(nullif(btrim(coalesce(new_name, '')), ''), full_name)
   where id = target_user_id;
end;
$$;

-- Deactivating a specialist returns their open work to the queue in the same
-- transaction, which is what the manager panel advertises.
create or replace function public.toggle_agent_status(
  target_user_id uuid,
  active_status boolean
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.assert_manager('toggle_agent_status');

  if target_user_id = auth.uid() then
    raise exception 'A manager cannot change their own account status' using errcode = '42501';
  end if;

  if not exists (select 1 from public.profiles p where p.id = target_user_id) then
    raise exception 'No such staff account' using errcode = 'P0002';
  end if;

  update public.profiles
     set is_active = active_status
   where id = target_user_id;

  if not active_status then
    update public.support_requests
       set assigned_to = null,
           status = 'open',
           updated_at = now()
     where assigned_to = target_user_id
       and status <> 'resolved';
  end if;
end;
$$;

create or replace function public.delete_staff_agent(target_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  perform public.assert_manager('delete_staff_agent');

  if target_user_id = auth.uid() then
    raise exception 'A manager cannot delete their own account' using errcode = '42501';
  end if;

  if not exists (select 1 from public.profiles p where p.id = target_user_id) then
    raise exception 'No such staff account' using errcode = 'P0002';
  end if;

  update public.support_requests
     set assigned_to = null,
         status = case when status = 'resolved' then 'resolved' else 'open' end,
         updated_at = now()
   where assigned_to = target_user_id;

  -- profiles.id cascades from auth.users; message and attachment authors are
  -- kept as NULL so the ticket history survives the account.
  delete from auth.users where id = target_user_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- staff scorecard for the manager panel and the analytics view
-- ---------------------------------------------------------------------------
create or replace function public.get_agents_overview()
returns table (
  id uuid,
  email text,
  full_name text,
  role text,
  is_active boolean,
  total_assigned bigint,
  total_resolved bigint,
  avg_rating numeric,
  total_ratings bigint
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_staff() then
    raise exception 'get_agents_overview is restricted to support staff' using errcode = '42501';
  end if;

  return query
  select
    p.id,
    p.email,
    coalesce(p.full_name, split_part(coalesce(p.email, ''), '@', 1)) as full_name,
    p.role,
    p.is_active,
    count(t.id) filter (where t.id is not null) as total_assigned,
    count(t.id) filter (where t.status = 'resolved') as total_resolved,
    coalesce(round(avg(t.manager_rating)::numeric, 2), 0) as avg_rating,
    count(t.manager_rating) as total_ratings
  from public.profiles p
  left join public.support_requests t on t.assigned_to = p.id
  where p.role in ('agent', 'manager')
  group by p.id, p.email, p.full_name, p.role, p.is_active
  order by p.is_active desc, p.full_name nulls last;
end;
$$;

-- ---------------------------------------------------------------------------
-- execution rights: nothing here is callable by anon except signup
-- ---------------------------------------------------------------------------
revoke all on function public.register_customer(text, text, text) from public;
grant execute on function public.register_customer(text, text, text) to anon, authenticated;

revoke all on function public.reopen_ticket(uuid) from public;
grant execute on function public.reopen_ticket(uuid) to authenticated;

revoke all on function public.create_staff_agent(text, text, text) from public;
grant execute on function public.create_staff_agent(text, text, text) to authenticated;

revoke all on function public.update_staff_agent(uuid, text, text, text) from public;
grant execute on function public.update_staff_agent(uuid, text, text, text) to authenticated;

revoke all on function public.toggle_agent_status(uuid, boolean) from public;
grant execute on function public.toggle_agent_status(uuid, boolean) to authenticated;

revoke all on function public.delete_staff_agent(uuid) from public;
grant execute on function public.delete_staff_agent(uuid) to authenticated;

revoke all on function public.get_agents_overview() from public;
grant execute on function public.get_agents_overview() to authenticated;

revoke all on function public.create_auth_user(text, text, text) from public;
revoke all on function public.assert_manager(text) from public;
