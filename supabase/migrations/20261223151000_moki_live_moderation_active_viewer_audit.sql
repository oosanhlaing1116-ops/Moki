create or replace function public.moki_live_host_ban_viewer(p_stream_id uuid,p_viewer_id uuid,p_reason text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;v_is_host boolean;v_reason text;
begin
 if v_uid is null or p_viewer_id is null or p_viewer_id=v_uid then raise exception 'Invalid viewer' using errcode='22023'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id for update;
 if not found or v_status is distinct from 'live' then raise exception 'Active LIVE required' using errcode='42501'; end if;
 v_is_host:=v_host=v_uid;
 if not v_is_host and not exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.host_id=v_host and m.moderator_id=v_uid and m.revoked_at is null) then raise exception 'Host or appointed moderator access required' using errcode='42501'; end if;
 if p_viewer_id=v_host then raise exception 'Cannot moderate the host' using errcode='42501'; end if;
 if not v_is_host and exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.moderator_id=p_viewer_id and m.revoked_at is null) then raise exception 'Moderators can only be moderated by the host' using errcode='42501'; end if;
 if not v_is_host and not exists(select 1 from public.moki_live_stream_viewers v where v.stream_id=p_stream_id and v.viewer_id=p_viewer_id and v.last_seen_at>now()-interval '90 seconds') then raise exception 'Viewer is not currently active' using errcode='22023'; end if;
 v_reason:=NULLIF(left(btrim(COALESCE(p_reason,'')),300),'');
 insert into public.moki_live_stream_bans(stream_id,viewer_id,host_id,reason) values(p_stream_id,p_viewer_id,v_host,v_reason)
 on conflict(stream_id,viewer_id) do update set reason=excluded.reason,created_at=now(),host_id=excluded.host_id;
 insert into public.moki_live_moderation_events(stream_id,viewer_id,host_id,action,details) values(p_stream_id,p_viewer_id,v_host,'viewer_banned',jsonb_build_object('actor_id',v_uid,'actor_role',case when v_is_host then 'host' else 'moderator' end,'reason',v_reason));
 return jsonb_build_object('ok',true,'banned',true);
end; $$;
create or replace function public.moki_live_host_mute_viewer(p_stream_id uuid,p_viewer_id uuid,p_minutes integer default 10,p_reason text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid();v_host uuid;v_status text;v_until timestamptz;v_is_host boolean;v_reason text;
begin
 if v_uid is null or p_viewer_id is null or p_viewer_id=v_uid or p_minutes not between 1 and 60 then raise exception 'Invalid mute request' using errcode='22023'; end if;
 select host_id,status into v_host,v_status from public.moki_live_streams where id=p_stream_id for update;
 if not found or v_status is distinct from 'live' then raise exception 'Active LIVE required' using errcode='42501'; end if;
 v_is_host:=v_host=v_uid;
 if not v_is_host and not exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.host_id=v_host and m.moderator_id=v_uid and m.revoked_at is null) then raise exception 'Host or appointed moderator access required' using errcode='42501'; end if;
 if p_viewer_id=v_host then raise exception 'Cannot moderate the host' using errcode='42501'; end if;
 if not v_is_host and exists(select 1 from public.moki_live_stream_moderators m where m.stream_id=p_stream_id and m.moderator_id=p_viewer_id and m.revoked_at is null) then raise exception 'Moderators can only be moderated by the host' using errcode='42501'; end if;
 if not v_is_host and not exists(select 1 from public.moki_live_stream_viewers v where v.stream_id=p_stream_id and v.viewer_id=p_viewer_id and v.last_seen_at>now()-interval '90 seconds') then raise exception 'Viewer is not currently active' using errcode='22023'; end if;
 v_until:=now()+make_interval(mins=>p_minutes);v_reason:=NULLIF(left(btrim(COALESCE(p_reason,'')),300),'');
 insert into public.moki_live_stream_mutes(stream_id,viewer_id,host_id,muted_until,reason) values(p_stream_id,p_viewer_id,v_host,v_until,v_reason)
 on conflict(stream_id,viewer_id) do update set host_id=excluded.host_id,muted_until=excluded.muted_until,reason=excluded.reason,created_at=now();
 insert into public.moki_live_moderation_events(stream_id,viewer_id,host_id,action,details) values(p_stream_id,p_viewer_id,v_host,'viewer_muted',jsonb_build_object('actor_id',v_uid,'actor_role',case when v_is_host then 'host' else 'moderator' end,'minutes',p_minutes,'reason',v_reason,'muted_until',v_until));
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
 delete from public.moki_live_stream_mutes where stream_id=p_stream_id and viewer_id=p_viewer_id;get diagnostics v_deleted=row_count;
 if v_deleted>0 then insert into public.moki_live_moderation_events(stream_id,viewer_id,host_id,action,details) values(p_stream_id,p_viewer_id,v_host,'viewer_unmuted',jsonb_build_object('actor_id',v_uid,'actor_role',case when v_is_host then 'host' else 'moderator' end)); end if;
 return jsonb_build_object('ok',true,'unmuted',v_deleted>0);
end; $$;
revoke all on function public.moki_live_host_ban_viewer(uuid,uuid,text) from public,anon;
revoke all on function public.moki_live_host_mute_viewer(uuid,uuid,integer,text) from public,anon;
revoke all on function public.moki_live_host_unmute_viewer(uuid,uuid) from public,anon;
grant execute on function public.moki_live_host_ban_viewer(uuid,uuid,text) to authenticated;
grant execute on function public.moki_live_host_mute_viewer(uuid,uuid,integer,text) to authenticated;
grant execute on function public.moki_live_host_unmute_viewer(uuid,uuid) to authenticated;