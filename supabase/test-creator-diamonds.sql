begin;
create table public.moki_test_creator_diamonds (
 creator_id uuid primary key references auth.users(id) on delete restrict,
 diamonds bigint not null default 0 check(diamonds >= 0),
 updated_at timestamptz not null default now()
);
create table public.moki_test_diamond_ledger (
 id uuid primary key default gen_random_uuid(),
 gift_id uuid not null unique references public.moki_test_gift_events(id) on delete restrict,
 creator_id uuid not null references auth.users(id) on delete restrict,
 diamonds bigint not null check(diamonds > 0),
 created_at timestamptz not null default now()
);
alter table public.moki_test_creator_diamonds enable row level security;
alter table public.moki_test_diamond_ledger enable row level security;
revoke all on public.moki_test_creator_diamonds,public.moki_test_diamond_ledger from public,anon,authenticated;
grant select on public.moki_test_creator_diamonds,public.moki_test_diamond_ledger to authenticated;
grant select,insert,update on public.moki_test_creator_diamonds to service_role;
grant select,insert on public.moki_test_diamond_ledger to service_role;
create policy creator_own_diamonds on public.moki_test_creator_diamonds for select to authenticated using ((select auth.uid())=creator_id);
create policy creator_own_ledger on public.moki_test_diamond_ledger for select to authenticated using ((select auth.uid())=creator_id);
create index moki_test_diamond_ledger_creator_idx on public.moki_test_diamond_ledger(creator_id,created_at desc);
commit;