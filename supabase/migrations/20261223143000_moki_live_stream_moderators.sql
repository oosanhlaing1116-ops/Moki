-- Moki LIVE scoped moderator roles and server-side enforcement.
create table if not exists public.moki_live_stream_moderators (
 stream_id uuid not null references public.moki_live_streams(id) on delete cascade,
 moderator_id uuid not null references auth.users(id) on delete cascade,
 host_id uuid not null references auth.users(id) on delete cascade,
 assigned_at timestamptz not null default now(),
 assigned_by uuid not null references auth.users(id),
 revoked_at timestamptz,
 primary key(stream_id,moderator_id),
 constraint moki_live_moderator_not_host check (moderator_id <> host_id)
);
create index if not exists moki_live_stream_moderators_active_idx on public.moki_live_stream_moderators(stream_id,moderator_id) where revoked_at is null;
alter table public.moki_live_stream_moderators enable row level security;
revoke all on public.moki_live_stream_moderators from anon,authenticated;
create table if not exists public.moki_live_moderator_events (
 id bigint generated always as identity primary key,
 stream_id uuid not null references public.moki_live_streams(id) on delete cascade,
 host_id uuid not null references auth.users(id),
 moderator_id uuid not null references auth.users(id),
 actor_id uuid not null references auth.users(id),
 action text not null check(action in ('assigned','revoked')),
 created_at timestamptz not null default now()
);
alter table public.moki_live_moderator_events enable row level security;
revoke all on public.moki_live_moderator_events from anon,authenticated;

create or replace function public.moki_live_host_set_moderator(p_stream_id uuid,p_moderator_id uuid,p_enabled boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;v_changed boolean:=false;v_rows integer:=0;
begin
 if v_uid is null or p_moderator_id is null or p_moderator_id=v_uid then raise exception 'Invalid moderator' using errcode='22023'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id for update;
 if not found or v_host is distinct from v_uid or v_status is distinct from 'live' then raise exception 'Active host access required' using errcode='42501'; end if;
 if p_enabled then
  insert into public.moki_live_stream_moderators(stream_id,moderator_id,host_id,assigned_by,revoked_at) values(p_stream_id,p_moderator_id,v_host,v_uid,null)
  on conflict(stream_id,moderator_id) do update set host_id=excluded.host_id,assigned_by=excluded.assigned_by,assigned_at=now(),revoked_at=null where public.moki_live_stream_moderators.revoked_at is not null;
  get diagnostics v_rows=row_count;v_changed:=v_rows>0;
  if v_changed then insert into public.moki_live_moderator_events(stream_id,host_id,moderator_id,actor_id,action) values(p_stream_id,v_host,p_moderator_id,v_uid,'assigned'); end if;
 else
  update public.moki_live_stream_moderators set revoked_at=now() where stream_id=p_stream_id and moderator_id=p_moderator_id and host_id=v_host and revoked_at is null;
  get diagnostics v_changed=row_count;
  if v_changed then insert into public.moki_live_moderator_events(stream_id,host_id,moderator_id,actor_id,action) values(p_stream_id,v_host,p_moderator_id,v_uid,'revoked'); end if;
 end if;
 return jsonb_build_object('ok',true,'enabled',p_enabled,'changed',v_changed);
end; $$;

create or replace function public.moki_live_host_list_moderators(p_stream_id uuid)
returns table(moderator_id uuid,assigned_at timestamptz) language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='42501'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id;
 if not found or v_host is distinct from v_uid or v_status is distinct from 'live' then raise exception 'Active host access required' using errcode='42501'; end if;
 return query select m.moderator_id,m.assigned_at from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.host_id=v_host and m.revoked_at is null order by m.assigned_at;
end; $$;

create or replace function public.moki_live_host_ban_viewer(p_stream_id uuid,p_viewer_id uuid,p_reason text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;v_is_host boolean;
begin
 if v_uid is null or p_viewer_id is null or p_viewer_id=v_uid then raise exception 'Invalid viewer' using errcode='22023'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id for update;
 if not found or v_status is distinct from 'live' then raise exception 'Active LIVE required' using errcode='42501'; end if;
 v_is_host:=v_host=v_uid;
 if not v_is_host and not exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.host_id=v_host and m.moderator_id=v_uid and m.revoked_at is null) then raise exception 'Host or appointed moderator access required' using errcode='42501'; end if;
 if p_viewer_id=v_host then raise exception 'Cannot moderate the host' using errcode='42501'; end if;
 if not v_is_host and exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.moderator_id=p_viewer_id and m.revoked_at is null) then raise exception 'Moderators can only be moderated by the host' using errcode='42501'; end if;
 insert into public.moki_live_stream_bans(stream_id,viewer_id,host_id,reason) values(p_stream_id,p_viewer_id,v_host,NULLIF(left(btrim(COALESCE(p_reason,'')),300),'')) on conflict(stream_id,viewer_id) do update set reason=excluded.reason,created_at=now(),host_id=excluded.host_id;
 return jsonb_build_object('ok',true,'banned',true);
end; $$;

create or replace function public.moki_live_host_mute_viewer(p_stream_id uuid,p_viewer_id uuid,p_minutes integer default 10,p_reason text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;v_until timestamptz;v_is_host boolean;
begin
 if v_uid is null or p_viewer_id is null or p_viewer_id=v_uid or p_minutes not between 1 and 60 then raise exception 'Invalid mute request' using errcode='22023'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id for update;
 if not found or v_status is distinct from 'live' then raise exception 'Active LIVE required' using errcode='42501'; end if;
 v_is_host:=v_host=v_uid;
 if not v_is_host and not exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.host_id=v_host and m.moderator_id=v_uid and m.revoked_at is null) then raise exception 'Host or appointed moderator access required' using errcode='42501'; end if;
 if p_viewer_id=v_host then raise exception 'Cannot moderate the host' using errcode='42501'; end if;
 if not v_is_host and exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.moderator_id=p_viewer_id and m.revoked_at is null) then raise exception 'Moderators can only be moderated by the host' using errcode='42501'; end if;
 v_until:=now()+make_interval(mins=>p_minutes);
 insert into public.moki_live_stream_mutes(stream_id,viewer_id,host_id,muted_until,reason) values(p_stream_id,p_viewer_id,v_host,v_until,NULLIF(left(btrim(COALESCE(p_reason,'')),300),'')) on conflict(stream_id,viewer_id) do update set host_id=excluded.host_id,muted_until=excluded.muted_until,reason=excluded.reason,created_at=now();
 return jsonb_build_object('ok',true,'muted_until',v_until);
end; $$;

create or replace function public.moki_live_host_unmute_viewer(p_stream_id uuid,p_viewer_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;v_deleted integer;v_is_host boolean;
begin
 if v_uid is null or p_viewer_id is null or p_viewer_id=v_uid then raise exception 'Invalid unmute request' using errcode='22023'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id for update;
 if not found or v_status is distinct from 'live' then raise exception 'Active LIVE required' using errcode='42501'; end if;
 v_is_host:=v_host=v_uid;
 if not v_is_host and not exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.host_id=v_host and m.moderator_id=v_uid and m.revoked_at is null) then raise exception 'Host or appointed moderator access required' using errcode='42501'; end if;
 if p_viewer_id=v_host then raise exception 'Cannot moderate the host' using errcode='42501'; end if;
 if not v_is_host and exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.moderator_id=p_viewer_id and m.revoked_at is null) then raise exception 'Moderators can only be moderated by the host' using errcode='42501'; end if;
 delete from public.moki_live_stream_mutes where stream_id=p_stream_id and viewer_id=p_viewer_id;
 get diagnostics v_deleted=row_count;
 return jsonb_build_object('ok',true,'unmuted',v_deleted>0);
end; $$;

create or replace function public.moki_live_host_list_moderation_events(p_stream_id uuid,p_limit integer default 20)
returns table(id bigint,viewer_id uuid,action text,details jsonb,created_at timestamptz) language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;
begin
 if v_uid is null then raise exception 'Authentication required' using errcode='42501'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id;
 if not found or v_status is distinct from 'live' or not (v_host=v_uid or exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.host_id=v_host and m.moderator_id=v_uid and m.revoked_at is null)) then raise exception 'Host or appointed moderator access required' using errcode='42501'; end if;
 return query select e.id,e.viewer_id,e.action,e.details,e.created_at from public.moki_live_moderation_events e where e.stream_id=p_stream_id order by e.created_at desc limit greatest(1,least(coalesce(p_limit,20),50));
end; $$;

revoke all on function public.moki_live_host_set_moderator(uuid,uuid,boolean) from public,anon;
revoke all on function public.moki_live_host_list_moderators(uuid) from public,anon;
revoke all on function public.moki_live_host_ban_viewer(uuid,uuid,text) from public,anon;
revoke all on function public.moki_live_host_mute_viewer(uuid,uuid,integer,text) from public,anon;
revoke all on function public.moki_live_host_unmute_viewer(uuid,uuid) from public,anon;
revoke all on function public.moki_live_host_list_moderation_events(uuid,integer) from public,anon;
grant execute on function public.moki_live_host_set_moderator(uuid,uuid,boolean) to authenticated;
grant execute on function public.moki_live_host_list_moderators(uuid) to authenticated;
grant execute on function public.moki_live_host_ban_viewer(uuid,uuid,text) to authenticated;
grant execute on function public.moki_live_host_mute_viewer(uuid,uuid,integer,text) to authenticated;
grant execute on function public.moki_live_host_unmute_viewer(uuid,uuid) to authenticated;
grant execute on function public.moki_live_host_list_moderation_events(uuid,integer) to authenticated;
