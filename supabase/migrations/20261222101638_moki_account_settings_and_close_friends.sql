create table if not exists public.moki_user_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  preferences jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  constraint moki_user_settings_preferences_object check (jsonb_typeof(preferences) = 'object')
);
alter table public.moki_user_settings enable row level security;
drop policy if exists "Users can read own Moki settings" on public.moki_user_settings;
create policy "Users can read own Moki settings" on public.moki_user_settings
  for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists "Users can insert own Moki settings" on public.moki_user_settings;
create policy "Users can insert own Moki settings" on public.moki_user_settings
  for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists "Users can update own Moki settings" on public.moki_user_settings;
create policy "Users can update own Moki settings" on public.moki_user_settings
  for update to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
revoke all on public.moki_user_settings from anon;
grant select, insert, update on public.moki_user_settings to authenticated;

create table if not exists public.moki_close_friends (
  user_id uuid not null references auth.users(id) on delete cascade,
  friend_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id),
  constraint moki_close_friends_no_self check (user_id <> friend_id)
);
alter table public.moki_close_friends enable row level security;
drop policy if exists "Users manage own close friends" on public.moki_close_friends;
create policy "Users manage own close friends" on public.moki_close_friends
  for all to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
revoke all on public.moki_close_friends from anon;
grant select, insert, delete on public.moki_close_friends to authenticated;
