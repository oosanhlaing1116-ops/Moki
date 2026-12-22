-- Apply only after reviewing and testing in the target database.
begin;
create table public.moki_test_payments (
 session_id text primary key check (session_id like 'cs_test_%'),
 user_id uuid not null references auth.users(id) on delete restrict,
 product text not null check (product = 'promote_test'),
 amount_minor integer not null check (amount_minor = 500),
 currency text not null check (currency = 'myr'),
 verified_at timestamptz not null default now()
);
alter table public.moki_test_payments enable row level security;
revoke all on public.moki_test_payments from public, anon, authenticated;
grant select on public.moki_test_payments to authenticated;
grant select, insert on public.moki_test_payments to service_role;
create policy moki_test_payments_own_read on public.moki_test_payments
 for select to authenticated using ((select auth.uid()) = user_id);
create index moki_test_payments_user_idx on public.moki_test_payments(user_id);
commit;
-- Test records only. Never count these as actual revenue or grant paid entitlements.
