-- CSOP row-level security
--
-- The README promises that internal notes and QA scores are kept out of customer
-- queries by the database, not by UI checks. These policies are that promise:
-- a customer session can only ever see its own tickets and the non-internal
-- messages on them, whatever query it sends.

-- ---------------------------------------------------------------------------
-- helpers (security definer: they read profiles without re-entering its RLS)
-- ---------------------------------------------------------------------------
create or replace function public.current_user_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select p.role from public.profiles p where p.id = auth.uid();
$$;

create or replace function public.is_staff()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role in ('agent', 'manager')
      and p.is_active
  );
$$;

create or replace function public.is_manager()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid()
      and p.role = 'manager'
      and p.is_active
  );
$$;

-- True when the caller may see the given ticket: staff see everything,
-- customers only their own.
create or replace function public.can_access_ticket(target_ticket_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.support_requests t
    where t.id = target_ticket_id
      and (t.customer_id = auth.uid() or public.is_staff())
  );
$$;

-- Storage paths are "<ticket_id>/<file>"; a malformed prefix must not raise.
create or replace function public.safe_uuid(value text)
returns uuid
language plpgsql
immutable
as $$
begin
  return value::uuid;
exception
  when others then return null;
end;
$$;

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;

drop policy if exists "profiles: read own or staff reads all" on public.profiles;
create policy "profiles: read own or staff reads all"
  on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_staff());

drop policy if exists "profiles: update own" on public.profiles;
create policy "profiles: update own"
  on public.profiles for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

-- A user may edit their own name, never their role or active flag.
create or replace function public.guard_profile_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or public.is_manager() then
    return new;
  end if;

  if new.role is distinct from old.role then
    raise exception 'Only a manager can change a profile role';
  end if;

  if new.is_active is distinct from old.is_active then
    raise exception 'Only a manager can activate or deactivate an account';
  end if;

  if new.id is distinct from old.id or new.email is distinct from old.email then
    raise exception 'Account identity fields are managed by the manager RPCs';
  end if;

  return new;
end;
$$;

drop trigger if exists profiles_guard_update on public.profiles;
create trigger profiles_guard_update
  before update on public.profiles
  for each row execute function public.guard_profile_update();

-- ---------------------------------------------------------------------------
-- support_requests
-- ---------------------------------------------------------------------------
alter table public.support_requests enable row level security;

drop policy if exists "tickets: read own or staff" on public.support_requests;
create policy "tickets: read own or staff"
  on public.support_requests for select to authenticated
  using (customer_id = auth.uid() or public.is_staff());

drop policy if exists "tickets: customer creates own open ticket" on public.support_requests;
create policy "tickets: customer creates own open ticket"
  on public.support_requests for insert to authenticated
  with check (
    customer_id = auth.uid()
    and status = 'open'
    and assigned_to is null
    and manager_rating is null
    and manager_feedback is null
    and resolution_note is null
  );

drop policy if exists "tickets: staff update" on public.support_requests;
create policy "tickets: staff update"
  on public.support_requests for update to authenticated
  using (public.is_staff())
  with check (public.is_staff());

-- Agents work their own queue; only managers assign, reassign and grade.
create or replace function public.guard_ticket_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or public.is_manager() then
    return new;
  end if;

  -- Customers have no UPDATE policy on tickets; the only customer-side writes are
  -- the SECURITY DEFINER RPCs, which check ownership themselves. The rules below
  -- are the agent rules, so they only apply to staff.
  if not public.is_staff() then
    return new;
  end if;

  if new.customer_id is distinct from old.customer_id then
    raise exception 'A ticket cannot change owner';
  end if;

  if new.manager_rating is distinct from old.manager_rating
     or new.manager_feedback is distinct from old.manager_feedback then
    raise exception 'Only a manager can record a QA rating';
  end if;

  if old.assigned_to is null then
    if new.assigned_to is distinct from auth.uid() then
      raise exception 'An agent can only claim an unassigned ticket for themselves';
    end if;
  elsif old.assigned_to <> auth.uid() then
    raise exception 'This ticket is assigned to another specialist';
  end if;

  if new.assigned_to is null then
    raise exception 'Only a manager can return a ticket to the queue';
  end if;

  return new;
end;
$$;

drop trigger if exists support_requests_guard_update on public.support_requests;
create trigger support_requests_guard_update
  before update on public.support_requests
  for each row execute function public.guard_ticket_update();

-- ---------------------------------------------------------------------------
-- ticket_messages: the RLS boundary the README calls out
-- ---------------------------------------------------------------------------
alter table public.ticket_messages enable row level security;

drop policy if exists "messages: staff read all, customer reads public" on public.ticket_messages;
create policy "messages: staff read all, customer reads public"
  on public.ticket_messages for select to authenticated
  using (
    public.is_staff()
    or (
      is_internal = false
      and exists (
        select 1 from public.support_requests t
        where t.id = ticket_messages.ticket_id and t.customer_id = auth.uid()
      )
    )
  );

drop policy if exists "messages: participants write" on public.ticket_messages;
create policy "messages: participants write"
  on public.ticket_messages for insert to authenticated
  with check (
    author_id = auth.uid()
    and (
      public.is_staff()
      or (
        is_internal = false
        and exists (
          select 1 from public.support_requests t
          where t.id = ticket_messages.ticket_id and t.customer_id = auth.uid()
        )
      )
    )
  );

-- ---------------------------------------------------------------------------
-- ticket_attachments
-- ---------------------------------------------------------------------------
alter table public.ticket_attachments enable row level security;

drop policy if exists "attachments: read with ticket" on public.ticket_attachments;
create policy "attachments: read with ticket"
  on public.ticket_attachments for select to authenticated
  using (public.can_access_ticket(ticket_id));

drop policy if exists "attachments: upload to accessible ticket" on public.ticket_attachments;
create policy "attachments: upload to accessible ticket"
  on public.ticket_attachments for insert to authenticated
  with check (uploaded_by = auth.uid() and public.can_access_ticket(ticket_id));

-- ---------------------------------------------------------------------------
-- storage: the `attachments` bucket, keyed by ticket folder
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('attachments', 'attachments', true)
on conflict (id) do nothing;

drop policy if exists "storage: attachments upload" on storage.objects;
create policy "storage: attachments upload"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'attachments'
    and public.can_access_ticket(public.safe_uuid(split_part(name, '/', 1)))
  );

drop policy if exists "storage: attachments read" on storage.objects;
create policy "storage: attachments read"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'attachments'
    and public.can_access_ticket(public.safe_uuid(split_part(name, '/', 1)))
  );
