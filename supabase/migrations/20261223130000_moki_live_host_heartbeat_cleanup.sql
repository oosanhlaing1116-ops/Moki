alter table public.moki_live_streams add column if not exists host_heartbeat_at timestamptz not null default now();
create index if not exists moki_live_streams_heartbeat_idx on public.moki_live_streams(status,host_heartbeat_at);
create or replace function public.moki_live_host_heartbeat(p_stream_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_user uuid:=auth.uid(); v_count integer;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 update public.moki_live_streams set host_heartbeat_at=now() where id=p_stream_id and host_id=v_user and status='live';
 get diagnostics v_count=row_count;
 return jsonb_build_object('ok',v_count=1,'active',v_count=1);
end $$;
create or replace function public.moki_live_cleanup_stale_streams()
returns integer language plpgsql security definer set search_path=''
as $$
declare v_count integer;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 update public.moki_live_streams set status='ended',ended_at=now() where status='live' and host_heartbeat_at < now()-interval '2 minutes';
 get diagnostics v_count=row_count;
 return v_count;
end $$;
revoke all on function public.moki_live_host_heartbeat(uuid) from public,anon;
revoke all on function public.moki_live_cleanup_stale_streams() from public,anon;
grant execute on function public.moki_live_host_heartbeat(uuid) to authenticated;
grant execute on function public.moki_live_cleanup_stale_streams() to authenticated;