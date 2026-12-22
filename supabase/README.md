# Database

The two frontends share one Supabase PostgreSQL project. Everything the apps rely
on is in this directory, so a fresh project can be rebuilt from the repository
instead of from memory.

```
supabase/
├── migrations/
│   ├── 20261222120000_core_schema.sql    tables, indexes, updated_at, profile bootstrap
│   ├── 20261222120100_rls_policies.sql   RLS, role guards, storage bucket + policies
│   └── 20261222120200_rpc_functions.sql  the seven RPCs the apps call
├── seed.sql                              demo accounts, tickets, thread and QA data
└── tests/
    ├── local_supabase_shim.sql           auth/storage/roles stand-in for CI only
    └── schema_test.sql                   RLS and RPC assertions
```

## Schema

| Table | Purpose |
| :--- | :--- |
| `profiles` | one row per auth user: `full_name`, `email`, `role` (`customer` / `agent` / `manager`), `is_active` |
| `support_requests` | the ticket: `title`, `description`, `category`, `priority`, `status`, `assigned_to`, `resolution_note`, `manager_rating`, `manager_feedback` |
| `ticket_messages` | the thread; `is_internal = true` marks a staff-only note |
| `ticket_attachments` | metadata for objects in the `attachments` storage bucket |

Column names match the `select` and `insert` payloads in
`customer-portal/src/api/*.ts` and
`support-workspace/src/app/core/services/*.service.ts`, so PostgREST embeds such
as `profiles:author_id ( full_name, role )` resolve without a client-side join.

## Access model

- A customer session reads only its own tickets, and only the messages where
  `is_internal = false`. That filter is a policy on `ticket_messages`, not a
  `where` clause in the React app.
- Agents see the whole queue and the internal notes, can claim an unassigned
  ticket for themselves, and cannot reassign someone else's work or record a QA
  rating.
- Managers can assign, reassign, grade and manage staff accounts.
- `register_customer` is the only function callable by `anon`; the other six
  require an authenticated session and check the caller's role inside the
  function.

## RPCs

| Function | Called from | Rule |
| :--- | :--- | :--- |
| `register_customer(email, password, name)` | portal signup | creates the auth user and a `customer` profile |
| `reopen_ticket(ticket_id)` | portal, resolved ticket | caller must own a currently resolved ticket |
| `create_staff_agent(email, password, name)` | manager panel | manager only |
| `update_staff_agent(id, email, name, password)` | manager panel | manager only; password optional |
| `toggle_agent_status(id, active)` | manager panel | manager only; deactivation returns open tickets to the queue |
| `delete_staff_agent(id)` | manager panel | manager only; ticket history is kept, author set to null |
| `get_agents_overview()` | analytics view | any active staff member |

## Running it

Against a Supabase project:

```bash
supabase link --project-ref <ref>
supabase db push          # applies supabase/migrations
psql "$DATABASE_URL" -f supabase/seed.sql   # optional demo data
```

The seed creates the accounts the login screens prefill: `customer@portal.com`,
`agent@support.com` and `manager@support.com`, all with `password123`.

Against a plain PostgreSQL server (what CI does):

```bash
psql -v ON_ERROR_STOP=1 -f supabase/tests/local_supabase_shim.sql
for f in supabase/migrations/*.sql; do psql -v ON_ERROR_STOP=1 -f "$f"; done
psql -v ON_ERROR_STOP=1 -f supabase/seed.sql
psql -v ON_ERROR_STOP=1 -f supabase/tests/schema_test.sql
```

`local_supabase_shim.sql` stands in for the auth schema, the storage schema and
the `anon` / `authenticated` roles that Supabase manages for you. It is a test
fixture: never run it against a real project.
