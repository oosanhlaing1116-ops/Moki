-- Harden SECURITY DEFINER functions by pinning search_path to an empty value.
-- All referenced application objects in these functions are schema-qualified.
alter function public.moki_admin_restore_account(uuid) set search_path = '';
alter function public.moki_admin_suspend_account(uuid,text) set search_path = '';
alter function public.moki_create_group(text,uuid[]) set search_path = '';
alter function public.moki_edit_message(uuid,text) set search_path = '';
alter function public.moki_group_unread_counts() set search_path = '';
alter function public.moki_is_active(uuid) set search_path = '';
alter function public.moki_is_blocked_between(uuid) set search_path = '';
alter function public.moki_is_group_member(uuid,uuid) set search_path = '';
alter function public.moki_manage_group(uuid,text,uuid,text) set search_path = '';
