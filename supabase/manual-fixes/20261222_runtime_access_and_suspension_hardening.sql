-- Moki runtime access, realtime account-status, and suspension hardening.
-- Safe to re-run: indexes/policies/publication membership are guarded or recreated.

-- App client permissions. Row-level security policies continue to enforce row ownership.
grant insert, update on public.messages to authenticated;
grant update on public.call_sessions to authenticated;
grant select, insert, update on public.moki_group_reads to authenticated;
grant select, insert, update, delete on public.moki_push_subscriptions to authenticated;

-- The push Edge Function uses the service role only on the server.
grant select on public.profiles to service_role;
grant select, delete on public.moki_push_subscriptions to service_role;

-- Allow a suspended user to read only their own profile status/reason.
-- Active-only restrictive policies below continue to block their writes and other tables.
alter policy moki_permanent_users_only on public.profiles
using (
  coalesce((select auth.jwt())->>'is_anonymous','false') <> 'true'
  and (
    (select public.moki_is_active((select auth.uid())))
    or id=(select auth.uid())
  )
)
with check (
  coalesce((select auth.jwt())->>'is_anonymous','false') <> 'true'
  and (select public.moki_is_active((select auth.uid())))
);

-- Split Block permissions by command so participant reads do not overlap with owner writes.
drop policy if exists own_blocks on public.moki_blocks;
drop policy if exists moki_blocks_insert_own on public.moki_blocks;
drop policy if exists moki_blocks_update_own on public.moki_blocks;
drop policy if exists moki_blocks_delete_own on public.moki_blocks;
create policy moki_blocks_insert_own on public.moki_blocks
for insert to authenticated with check (user_id=(select auth.uid()));
create policy moki_blocks_update_own on public.moki_blocks
for update to authenticated using (user_id=(select auth.uid()))
with check (user_id=(select auth.uid()));
create policy moki_blocks_delete_own on public.moki_blocks
for delete to authenticated using (user_id=(select auth.uid()));

-- Keep push subscription ownership/admin reads under one policy.
drop policy if exists moki_push_subscriptions_admin_read on public.moki_push_subscriptions;
alter policy moki_push_subscriptions_select_own on public.moki_push_subscriptions
using (
  user_id=(select auth.uid())
  or exists (select 1 from public.moki_admins a where a.user_id=(select auth.uid()))
);
alter policy moki_push_subscriptions_delete_own on public.moki_push_subscriptions
using (user_id=(select auth.uid()));
alter policy moki_push_subscriptions_insert_own on public.moki_push_subscriptions
with check (user_id=(select auth.uid()));
alter policy moki_push_subscriptions_update_own on public.moki_push_subscriptions
using (user_id=(select auth.uid()))
with check (user_id=(select auth.uid()));

-- Remove duplicate permissive policies; the common restrictive active-account guard remains.
drop policy if exists moki_message_reactions_active_account on public.moki_message_reactions;
drop policy if exists moki_pinned_active_account_required on public.moki_pinned_messages;
drop policy if exists moki_pinned_permanent_users_only on public.moki_pinned_messages;

-- Foreign-key indexes for call, group, reaction, pin, favorite, and watch-history lookups.
create index if not exists call_sessions_caller_id_idx on public.call_sessions(caller_id);
create index if not exists call_signals_sender_id_idx on public.call_signals(sender_id);
create index if not exists moki_favorites_post_id_idx on public.moki_favorites(post_id);
create index if not exists moki_group_messages_sender_id_idx on public.moki_group_messages(sender_id);
create index if not exists moki_group_reads_user_id_idx on public.moki_group_reads(user_id);
create index if not exists moki_groups_created_by_idx on public.moki_groups(created_by);
create index if not exists moki_message_reactions_user_id_idx on public.moki_message_reactions(user_id);
create index if not exists moki_pinned_messages_pinned_by_idx on public.moki_pinned_messages(pinned_by);
create index if not exists moki_pinned_messages_user_a_idx on public.moki_pinned_messages(user_a);
create index if not exists moki_pinned_messages_user_b_idx on public.moki_pinned_messages(user_b);
create index if not exists moki_watch_history_post_id_idx on public.moki_watch_history(post_id);

-- Suspend action removes push endpoints and ends active calls immediately.
create or replace function public.moki_admin_suspend_account(target_user_id uuid, reason text default null)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public, pg_temp
as $function$
begin
  if auth.uid() is null or not exists (
    select 1 from public.moki_admins a where a.user_id = auth.uid()
  ) then
    raise exception 'Admin access only' using errcode = '42501';
  end if;

  if target_user_id = auth.uid() then
    raise exception 'You cannot suspend your own admin account';
  end if;

  update public.profiles
  set account_status = 'suspended',
      suspension_reason = nullif(left(trim(coalesce(reason,'')),500),''),
      suspended_at = now(),
      suspended_by = auth.uid(),
      updated_at = now()
  where id = target_user_id;

  if not found then raise exception 'Moki profile not found'; end if;

  delete from public.moki_push_subscriptions
  where user_id = target_user_id;

  update public.call_sessions
  set status = 'ended',
      ended_at = coalesce(ended_at, now())
  where (caller_id = target_user_id or callee_id = target_user_id)
    and status in ('ringing','accepted');
end;
$function$;

-- Realtime notification for the signed-in user's own account status changes.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname='supabase_realtime' and schemaname='public' and tablename='profiles'
  ) then
    alter publication supabase_realtime add table public.profiles;
  end if;
end $$;
