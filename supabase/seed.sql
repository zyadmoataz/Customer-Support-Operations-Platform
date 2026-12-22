-- CSOP demo seed
--
-- Matches the demo credentials the login screens prefill:
--   customer@portal.com  / password123   (React portal)
--   agent@support.com    / password123   (Angular workspace)
--   manager@support.com  / password123   (Angular workspace)
--
-- Run after the migrations: supabase db reset, or psql -f supabase/seed.sql.
-- Safe to re-run: every insert is guarded by its fixed id or email.

do $$
declare
  v_manager   uuid := '11111111-1111-4111-8111-111111111111';
  v_agent     uuid := '22222222-2222-4222-8222-222222222222';
  v_agent_two uuid := '33333333-3333-4333-8333-333333333333';
  v_customer  uuid := '44444444-4444-4444-8444-444444444444';
  v_customer2 uuid := '55555555-5555-4555-8555-555555555555';

  t_billing   uuid := 'a0000000-0000-4000-8000-000000000001';
  t_login     uuid := 'a0000000-0000-4000-8000-000000000002';
  t_export    uuid := 'a0000000-0000-4000-8000-000000000003';
  t_feature   uuid := 'a0000000-0000-4000-8000-000000000004';
  t_outage    uuid := 'a0000000-0000-4000-8000-000000000005';
  t_invoice   uuid := 'a0000000-0000-4000-8000-000000000006';
  t_reopened  uuid := 'a0000000-0000-4000-8000-000000000007';
  t_unassigned uuid := 'a0000000-0000-4000-8000-000000000008';
begin
  -- accounts ------------------------------------------------------------
  if not exists (select 1 from auth.users where id = v_manager) then
    perform public.create_auth_user('manager@support.com', 'password123', 'Nour Hassan');
    update public.profiles set role = 'manager', full_name = 'Nour Hassan'
      where id = (select id from auth.users where email = 'manager@support.com');
  end if;

  if not exists (select 1 from auth.users where id = v_agent) then
    perform public.create_auth_user('agent@support.com', 'password123', 'Karim Adel');
    update public.profiles set role = 'agent', full_name = 'Karim Adel'
      where id = (select id from auth.users where email = 'agent@support.com');
  end if;

  if not exists (select 1 from auth.users where id = v_agent_two) then
    perform public.create_auth_user('agent2@support.com', 'password123', 'Salma Fathy');
    update public.profiles set role = 'agent', full_name = 'Salma Fathy'
      where id = (select id from auth.users where email = 'agent2@support.com');
  end if;

  if not exists (select 1 from auth.users where id = v_customer) then
    perform public.create_auth_user('customer@portal.com', 'password123', 'Omar Said');
  end if;

  if not exists (select 1 from auth.users where id = v_customer2) then
    perform public.create_auth_user('customer2@portal.com', 'password123', 'Layla Mostafa');
  end if;

  v_manager   := (select id from auth.users where email = 'manager@support.com');
  v_agent     := (select id from auth.users where email = 'agent@support.com');
  v_agent_two := (select id from auth.users where email = 'agent2@support.com');
  v_customer  := (select id from auth.users where email = 'customer@portal.com');
  v_customer2 := (select id from auth.users where email = 'customer2@portal.com');

  -- tickets -------------------------------------------------------------
  insert into public.support_requests
    (id, customer_id, assigned_to, title, description, category, priority, status,
     resolution_note, manager_rating, manager_feedback, created_at, updated_at)
  values
    (t_billing, v_customer, v_agent,
     'Invoice charged twice for the October cycle',
     'My card was charged twice on 3 October. I only have one subscription and one receipt in my inbox for the second charge.',
     'Billing & Plans', 'high', 'in_progress',
     null, null, null,
     now() - interval '2 days', now() - interval '6 hours'),

    (t_login, v_customer, v_agent,
     'Password reset link expires before I can open it',
     'The reset email arrives about ten minutes late and the link is already dead when I click it. Happens on both phone and laptop.',
     'Account Access', 'urgent', 'resolved',
     'Reset tokens were being issued with a one minute TTL after the mail relay change. Tokens now last 60 minutes and the relay delay is fixed. Verified with the reporter.',
     5, 'Clean diagnosis and a same-day fix. Kept the thread updated throughout.',
     now() - interval '9 days', now() - interval '7 days'),

    (t_export, v_customer2, v_agent_two,
     'CSV export of ticket history stops at 500 rows',
     'I need a full audit export for the quarter. The download finishes but the file always stops at exactly 500 rows.',
     'Technical Issue', 'medium', 'in_progress',
     null, null, null,
     now() - interval '1 day', now() - interval '3 hours'),

    (t_feature, v_customer2, null,
     'Bulk assign tickets to a specialist',
     'Selecting twenty tickets one at a time to assign them is slow. A multi-select with a single assign action would save the team an hour a week.',
     'Feature Request', 'low', 'open',
     null, null, null,
     now() - interval '5 hours', now() - interval '5 hours'),

    (t_outage, v_customer, v_agent,
     'Dashboard shows stale counters after the outage',
     'Since yesterday the open/resolved counters on my dashboard stay at the old numbers until I hard refresh.',
     'Technical Issue', 'high', 'resolved',
     'Realtime channel was not resubscribing after a reconnect. Subscriptions now re-establish on reconnect and the counters refresh. Monitored for 24 hours.',
     4, 'Good fix, the note could have listed the affected browsers.',
     now() - interval '14 days', now() - interval '12 days'),

    (t_invoice, v_customer2, v_agent_two,
     'Need a VAT invoice for September',
     'Finance needs a VAT invoice for the September payment, addressed to the company rather than to me personally.',
     'Billing & Plans', 'medium', 'open',
     null, null, null,
     now() - interval '3 days', now() - interval '3 days'),

    (t_reopened, v_customer, v_agent,
     'Attachment upload fails on files above 8 MB',
     'Uploads above roughly 8 MB fail with a generic error. Smaller files work fine.',
     'Technical Issue', 'high', 'open',
     null, null, null,
     now() - interval '6 days', now() - interval '4 days'),

    (t_unassigned, v_customer2, null,
     'Two-factor codes arrive after they expire',
     'The SMS code arrives about five minutes after I request it, so it is already invalid when I type it.',
     'Account Access', 'urgent', 'open',
     null, null, null,
     now() - interval '40 minutes', now() - interval '40 minutes')
  on conflict (id) do nothing;

  -- conversation --------------------------------------------------------
  insert into public.ticket_messages (id, ticket_id, author_id, body, is_internal, created_at)
  values
    ('b0000000-0000-4000-8000-000000000001', t_billing, v_customer,
     'Attaching both receipts: one from 3 October and one from 4 October.', false, now() - interval '2 days'),
    ('b0000000-0000-4000-8000-000000000002', t_billing, v_agent,
     'Thanks, I can see the duplicate. Checking with billing now.', false, now() - interval '47 hours'),
    ('b0000000-0000-4000-8000-000000000003', t_billing, v_agent,
     'Stripe shows a retry that succeeded twice. Refund approved, waiting on the finance batch tonight.', true, now() - interval '40 hours'),

    ('b0000000-0000-4000-8000-000000000004', t_login, v_customer,
     'I cannot get back into my account at all, this is blocking my whole team.', false, now() - interval '9 days'),
    ('b0000000-0000-4000-8000-000000000005', t_login, v_agent,
     'Token TTL was one minute after the relay change. Raised it to sixty minutes and fixed the relay delay.', false, now() - interval '8 days'),

    ('b0000000-0000-4000-8000-000000000006', t_export, v_customer2,
     'Any update on the export limit?', false, now() - interval '8 hours'),
    ('b0000000-0000-4000-8000-000000000007', t_export, v_agent_two,
     'Reproduced it: the endpoint caps at 500 and ignores the cursor. Patching the pagination next.', true, now() - interval '4 hours'),

    ('b0000000-0000-4000-8000-000000000008', t_outage, v_agent,
     'Realtime resubscribe is merged and deployed. Watching the counters for a day before closing.', false, now() - interval '13 days'),

    ('b0000000-0000-4000-8000-000000000009', t_reopened, v_customer,
     'The error came back this morning on a 9 MB PDF, so I am reopening this.', false, now() - interval '4 days')
  on conflict (id) do nothing;

  -- attachment metadata (paths follow "<ticket_id>/<timestamp>_<name>") ----
  insert into public.ticket_attachments (id, ticket_id, uploaded_by, file_path, file_name, file_size, file_type, created_at)
  values
    ('c0000000-0000-4000-8000-000000000001', t_billing, v_customer,
     t_billing::text || '/1767000000000_october-receipt.pdf', 'october-receipt.pdf', 184320, 'application/pdf',
     now() - interval '2 days'),
    ('c0000000-0000-4000-8000-000000000002', t_reopened, v_customer,
     t_reopened::text || '/1767200000000_quarterly-report.pdf', 'quarterly-report.pdf', 9437184, 'application/pdf',
     now() - interval '4 days')
  on conflict (id) do nothing;
end;
$$;
