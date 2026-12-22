-- Applied migration: add_group_admin_transfer
-- Transfers the group's admin role atomically through moki_manage_group.
-- Only the current group admin can transfer to an existing member.
-- The former admin becomes a regular member.
create or replace function public.moki_manage_group(
 p_group_id uuid,
 p_action text,
 p_member_id uuid default null,
 p_name text default null
) returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
 v_uid uuid:=auth.uid();
 v_role text;
 v_target_role text;
 v_count integer;
begin
 if v_uid is null or not public.moki_is_active(v_uid) or coalesce(auth.jwt()->>'is_anonymous','false')='true' then
  raise exception 'Active permanent account required';
 end if;
 select role into v_role from public.moki_group_members where group_id=p_group_id and user_id=v_uid;
 if v_role is null then raise exception 'Group membership required'; end if;
 if p_action='rename' then
  if v_role<>'admin' then raise exception 'Only group admins can rename'; end if;
  if length(btrim(coalesce(p_name,''))) not between 2 and 60 then raise exception 'Group name must be 2-60 characters'; end if;
  update public.moki_groups set name=btrim(p_name) where id=p_group_id;
  return jsonb_build_object('ok',true,'name',btrim(p_name));
 elsif p_action='add' then
  if v_role<>'admin' then raise exception 'Only group admins can add members'; end if;
  if p_member_id is null or p_member_id=v_uid then raise exception 'Choose a valid friend'; end if;
  if exists(select 1 from public.moki_group_members where group_id=p_group_id and user_id=p_member_id) then raise exception 'Already a group member'; end if;
  if (select count(*) from public.moki_group_members where group_id=p_group_id)>=50 then raise exception 'Group is full (50 members maximum)'; end if;
  if not public.moki_is_active(p_member_id) then raise exception 'Selected account is not active'; end if;
  if not exists(select 1 from public.friendships f where f.status='accepted' and ((f.requester_id=v_uid and f.addressee_id=p_member_id) or (f.addressee_id=v_uid and f.requester_id=p_member_id))) then raise exception 'You can add accepted friends only'; end if;
  insert into public.moki_group_members(group_id,user_id,role) values(p_group_id,p_member_id,'member');
  return jsonb_build_object('ok',true);
 elsif p_action='remove' then
  if v_role<>'admin' then raise exception 'Only group admins can remove members'; end if;
  if p_member_id is null or p_member_id=v_uid then raise exception 'Use leave action to remove yourself'; end if;
  select role into v_target_role from public.moki_group_members where group_id=p_group_id and user_id=p_member_id;
  if v_target_role is null then raise exception 'Member not found'; end if;
  if v_target_role='admin' then raise exception 'Cannot remove another admin'; end if;
  delete from public.moki_group_members where group_id=p_group_id and user_id=p_member_id;
  return jsonb_build_object('ok',true);
 elsif p_action='transfer_admin' then
  if v_role<>'admin' then raise exception 'Only the current group admin can transfer ownership'; end if;
  if p_member_id is null or p_member_id=v_uid then raise exception 'Choose another group member'; end if;
  select role into v_target_role from public.moki_group_members where group_id=p_group_id and user_id=p_member_id for update;
  if v_target_role is null then raise exception 'Selected member not found'; end if;
  update public.moki_group_members set role='member' where group_id=p_group_id and user_id=v_uid;
  update public.moki_group_members set role='admin' where group_id=p_group_id and user_id=p_member_id;
  return jsonb_build_object('ok',true,'new_admin_id',p_member_id);
 elsif p_action='leave' then
  select count(*) into v_count from public.moki_group_members where group_id=p_group_id;
  if v_role='admin' and v_count>1 then raise exception 'Admin must assign another admin before leaving'; end if;
  delete from public.moki_group_members where group_id=p_group_id and user_id=v_uid;
  if v_count=1 then delete from public.moki_groups where id=p_group_id; end if;
  return jsonb_build_object('ok',true);
 else
  raise exception 'Unsupported group action';
 end if;
end $function$;
