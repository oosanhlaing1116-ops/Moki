drop policy if exists moki_live_comments_preference_guard on public.moki_live_signals;
create policy moki_live_comments_preference_guard
on public.moki_live_signals
as restrictive
for insert
to authenticated
with check (
  signal_type <> 'comment'
  or coalesce(
    (
      select (s.preferences ->> 'live_comments')::boolean
      from public.moki_user_settings s
      where s.user_id = auth.uid()
    ),
    true
  )
);
