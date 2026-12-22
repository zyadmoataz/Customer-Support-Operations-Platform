-- CSOP schema + RLS tests
--
-- Runs against a plain PostgreSQL after: local_supabase_shim.sql, the
-- migrations in order, and seed.sql. Every check raises on failure, so
-- `psql -v ON_ERROR_STOP=1 -f supabase/tests/schema_test.sql` exits non-zero
-- when a policy, grant or RPC regresses.
--
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/schema_test.sql

\set ON_ERROR_STOP on
\set QUIET on
set client_min_messages to notice;

create or replace function pg_temp.expect(condition boolean, label text)
returns void language plpgsql as $$
begin
  if condition is not true then
    raise exception 'FAILED: %', label;
  end if;
  raise notice 'ok - %', label;
end;
$$;

create or replace function pg_temp.expect_error(statement text, label text)
returns void language plpgsql as $$
begin
  begin
    execute statement;
  exception when others then
    raise notice 'ok - % (%)', label, sqlerrm;
    return;
  end;
  raise exception 'FAILED (allowed, should have been blocked): %', label;
end;
$$;

create or replace function pg_temp.act_as(uid uuid, api_role text default 'authenticated')
returns void language plpgsql as $$
begin
  perform set_config('role', api_role, true);
  perform set_config('request.jwt.claim.sub', coalesce(uid::text, ''), true);
  perform set_config('request.jwt.claim.role', api_role, true);
end;
$$;

-- fixture ids ---------------------------------------------------------------
select id as manager_id  from auth.users where email = 'manager@support.com'  \gset
select id as agent_id    from auth.users where email = 'agent@support.com'    \gset
select id as agent2_id   from auth.users where email = 'agent2@support.com'   \gset
select id as customer_id from auth.users where email = 'customer@portal.com'  \gset
select id as customer2_id from auth.users where email = 'customer2@portal.com' \gset
select id as ticket_billing_id from public.support_requests where title like 'Invoice charged twice%' \gset
select id as ticket_export_id  from public.support_requests where title like 'CSV export%' \gset
select id as ticket_feature_id from public.support_requests where title like 'Bulk assign%' \gset
select id as ticket_login_id   from public.support_requests where title like 'Password reset%' \gset
select id as ticket_unassigned_id from public.support_requests where title like 'Two-factor codes%' \gset

\echo '--- structure'
select pg_temp.expect(
  (select count(*) from pg_tables where schemaname = 'public'
     and tablename in ('profiles', 'support_requests', 'ticket_messages', 'ticket_attachments')) = 4,
  'the four tables exist');

select pg_temp.expect(
  (select bool_and(rowsecurity) from pg_tables where schemaname = 'public'
     and tablename in ('profiles', 'support_requests', 'ticket_messages', 'ticket_attachments')),
  'row level security is enabled on every table');

select pg_temp.expect(
  (select count(*) from pg_policies where schemaname = 'public') >= 8,
  'policies exist for tickets, messages, attachments, profiles and storage');

select pg_temp.expect(
  (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname in ('register_customer', 'reopen_ticket', 'create_staff_agent',
                        'update_staff_agent', 'toggle_agent_status', 'delete_staff_agent',
                        'get_agents_overview')) = 7,
  'all seven RPCs the apps call are defined');

select pg_temp.expect(
  not has_function_privilege('anon', 'public.get_agents_overview()', 'execute')
  and not has_function_privilege('anon', 'public.create_staff_agent(text,text,text)', 'execute'),
  'anon cannot execute the staff RPCs');

select pg_temp.expect(
  has_function_privilege('anon', 'public.register_customer(text,text,text)', 'execute'),
  'anon can execute customer signup');

select pg_temp.expect(
  (select public = true from storage.buckets where id = 'attachments'),
  'the attachments storage bucket is public (both apps use getPublicUrl)');

\echo '--- customer isolation'
begin;
select pg_temp.act_as(:'customer_id');

select pg_temp.expect(
  (select count(*) from public.support_requests) = 4,
  'customer sees exactly their own four tickets');

select pg_temp.expect(
  not exists (select 1 from public.support_requests where id = :'ticket_export_id'),
  'another customer''s ticket is invisible');

select pg_temp.expect(
  not exists (select 1 from public.ticket_messages where is_internal),
  'internal staff notes are invisible to the customer');

select pg_temp.expect(
  (select count(*) from public.ticket_messages where ticket_id = :'ticket_billing_id') = 2,
  'customer reads the two public replies on their ticket and not the internal note');

select pg_temp.expect_error(
  format('insert into public.support_requests (customer_id, title, description, category, priority)
          values (%L, %L, %L, %L, %L)',
         :'customer2_id', 'Ticket on someone else''s behalf', 'Should be blocked by RLS.', 'Technical Issue', 'low'),
  'customer cannot open a ticket for another account');

select pg_temp.expect_error(
  format('insert into public.ticket_messages (ticket_id, author_id, body, is_internal)
          values (%L, %L, %L, true)',
         :'ticket_billing_id', :'customer_id', 'sneaky internal note'),
  'customer cannot post an internal note');

update public.support_requests set status = 'resolved' where id = :'ticket_billing_id';
select pg_temp.expect(
  (select status from public.support_requests where id = :'ticket_billing_id') = 'in_progress',
  'customer cannot resolve their own ticket directly (no update policy: reopen goes through the RPC)');

select pg_temp.expect(
  (select count(*) from public.ticket_attachments where ticket_id = :'ticket_billing_id') = 1,
  'customer sees the attachments on their ticket');
rollback;

\echo '--- agent scope'
begin;
select pg_temp.act_as(:'agent_id');

select pg_temp.expect(
  (select count(*) from public.support_requests) = 8,
  'an agent sees the whole queue');

select pg_temp.expect(
  (select count(*) from public.ticket_messages where is_internal) = 2,
  'an agent reads internal notes');

select pg_temp.expect_error(
  format('update public.support_requests set manager_rating = 1 where id = %L', :'ticket_billing_id'),
  'an agent cannot record a QA rating');

select pg_temp.expect_error(
  format('update public.support_requests set assigned_to = %L where id = %L', :'agent2_id', :'ticket_export_id'),
  'an agent cannot reassign another specialist''s ticket');

select pg_temp.expect(
  (select count(*) from public.get_agents_overview()) >= 3,
  'an agent can read the staff scorecard');

update public.support_requests
   set assigned_to = :'agent_id', status = 'in_progress'
 where id = :'ticket_unassigned_id' and assigned_to is null;
select pg_temp.expect(
  (select assigned_to from public.support_requests where id = :'ticket_unassigned_id') = :'agent_id',
  'an agent can claim an unassigned ticket');

select pg_temp.expect_error(
  format('select public.create_staff_agent(%L, %L, %L)',
         'nope@support.com', 'password123', 'Nope'),
  'an agent cannot create staff accounts');
rollback;

\echo '--- manager capabilities'
begin;
select pg_temp.act_as(:'manager_id');

update public.support_requests
   set manager_rating = 5, manager_feedback = 'Thorough write-up.'
 where id = :'ticket_billing_id';
select pg_temp.expect(
  (select manager_rating from public.support_requests where id = :'ticket_billing_id') = 5,
  'a manager can record a QA rating');

update public.support_requests set assigned_to = :'agent2_id', status = 'in_progress'
 where id = :'ticket_feature_id';
select pg_temp.expect(
  (select assigned_to from public.support_requests where id = :'ticket_feature_id') = :'agent2_id',
  'a manager can assign a ticket to any specialist');

select public.toggle_agent_status(:'agent2_id', false);
select pg_temp.expect(
  (select not is_active from public.profiles where id = :'agent2_id'),
  'a manager can deactivate a specialist');
select pg_temp.expect(
  (select assigned_to is null and status = 'open' from public.support_requests where id = :'ticket_export_id'),
  'deactivating a specialist returns their open tickets to the queue');
select public.toggle_agent_status(:'agent2_id', true);

select pg_temp.expect_error(
  format('select public.toggle_agent_status(%L, false)', :'manager_id'),
  'a manager cannot deactivate their own account');
rollback;

\echo '--- customer reopen'
begin;
select pg_temp.act_as(:'customer_id');
select public.reopen_ticket(:'ticket_login_id');
select pg_temp.expect(
  (select status from public.support_requests where id = :'ticket_login_id') = 'open',
  'a customer can reopen their own resolved ticket');
rollback;

begin;
select pg_temp.act_as(:'customer2_id');
select pg_temp.expect_error(
  format('select public.reopen_ticket(%L)', :'ticket_login_id'),
  'a customer cannot reopen someone else''s ticket');
rollback;

\echo '--- signup'
begin;
select pg_temp.act_as(null, 'anon');
select public.register_customer('New.Person@Example.com', 'password123', 'New Person');

-- anon cannot read profiles, so inspect the result with the role reset
select pg_temp.act_as(null, 'none');

select pg_temp.expect(
  (select p.role from public.profiles p join auth.users u on u.id = p.id
    where u.email = 'new.person@example.com') = 'customer',
  'signup creates a customer profile with a lowercased email');

select pg_temp.expect(
  (select encrypted_password = extensions.crypt('password123', encrypted_password)
     from auth.users where email = 'new.person@example.com'),
  'the stored password verifies against the bcrypt hash');

select pg_temp.act_as(null, 'anon');
select pg_temp.expect_error(
  $$select public.register_customer('new.person@example.com', 'password123', 'Duplicate')$$,
  'signup rejects a duplicate email');
rollback;

\echo 'all CSOP schema checks passed'
