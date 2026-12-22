drop policy if exists moki_live_comments_preference_guard on public.moki_live_signals;
create policy moki_live_comments_preference_guard
on public.moki_live_signals
as restrictive
for insert
to authenticated
with check (
  signal_type <> 'comment'
  or exists (
    select 1
    from public.moki_live_streams stream
    left join public.moki_user_settings settings
      on settings.user_id = stream.host_id
    where stream.id = moki_live_signals.stream_id
      and coalesce((settings.preferences ->> 'live_comments')::boolean, true)
  )
);
