create table if not exists public.moki_live_stream_viewers (
 stream_id uuid not null references public.moki_live_streams(id) on delete cascade,
 viewer_id uuid not null references auth.users(id) on delete cascade,
 joined_at timestamptz not null default now(),
 last_seen_at timestamptz not null default now(),
 primary key(stream_id,viewer_id)
);
create index if not exists moki_live_stream_viewers_active_idx on public.moki_live_stream_viewers(stream_id,last_seen_at desc);
alter table public.moki_live_stream_viewers enable row level security;
revoke all on public.moki_live_stream_viewers from anon,authenticated;
create or replace function public.moki_live_register_viewer(p_stream_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='42501'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id;
 if not found or v_status is distinct from 'live' or v_host=v_uid then raise exception 'Active viewer access required' using errcode='42501'; end if;
 if exists(select 1 from public.moki_live_stream_bans b where b.stream_id=p_stream_id and b.viewer_id=v_uid) then raise exception 'You are blocked from this LIVE' using errcode='42501'; end if;
 insert into public.moki_live_stream_viewers(stream_id,viewer_id) values(p_stream_id,v_uid) on conflict(stream_id,viewer_id) do update set last_seen_at=now();
 return jsonb_build_object('ok',true);
end; $$;
create or replace function public.moki_live_leave_viewer(p_stream_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_count integer;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='42501'; end if;
 delete from public.moki_live_stream_viewers where stream_id=p_stream_id and viewer_id=v_uid;
 get diagnostics v_count=row_count;
 return jsonb_build_object('ok',true,'removed',v_count>0);
end; $$;
create or replace function public.moki_live_list_moderatable_viewers(p_stream_id uuid)
returns table(viewer_id uuid,joined_at timestamptz,last_seen_at timestamptz)
language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='42501'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id;
 if not found or v_status is distinct from 'live' then raise exception 'Active LIVE required' using errcode='42501'; end if;
 if v_uid is distinct from v_host and not exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.host_id=v_host and m.moderator_id=v_uid and m.revoked_at is null) then raise exception 'Host or appointed moderator access required' using errcode='42501'; end if;
 return query select v.viewer_id,v.joined_at,v.last_seen_at from public.moki_live_stream_viewers v where v.stream_id=p_stream_id and v.viewer_id<>v_host and v.last_seen_at>now()-interval '90 seconds' order by v.joined_at;
end; $$;
revoke all on function public.moki_live_register_viewer(uuid) from public,anon;
revoke all on function public.moki_live_leave_viewer(uuid) from public,anon;
revoke all on function public.moki_live_list_moderatable_viewers(uuid) from public,anon;
grant execute on function public.moki_live_register_viewer(uuid) to authenticated;
grant execute on function public.moki_live_leave_viewer(uuid) to authenticated;
grant execute on function public.moki_live_list_moderatable_viewers(uuid) to authenticated;