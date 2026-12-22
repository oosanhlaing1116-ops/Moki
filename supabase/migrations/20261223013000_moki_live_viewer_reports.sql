create table if not exists public.moki_live_reports (
 id uuid primary key default gen_random_uuid(),
 stream_id uuid not null references public.moki_live_streams(id) on delete cascade,
 host_id uuid not null references auth.users(id) on delete cascade,
 reporter_id uuid not null references auth.users(id) on delete cascade,
 reason text not null check (char_length(btrim(reason)) between 10 and 500),
 status text not null default 'pending' check (status in ('pending','reviewed','dismissed')),
 resolution_note text,
 reviewed_by uuid references auth.users(id) on delete set null,
 reviewed_at timestamptz,
 created_at timestamptz not null default now(),
 unique(stream_id, reporter_id),
 check (host_id <> reporter_id)
);
create index if not exists moki_live_reports_status_created_idx on public.moki_live_reports(status, created_at desc);
alter table public.moki_live_reports enable row level security;
revoke all on public.moki_live_reports from public, anon, authenticated;
create or replace function public.moki_live_submit_report(p_stream_id uuid,p_reason text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_user uuid := auth.uid(); v_host uuid; v_status text;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 if char_length(btrim(coalesce(p_reason,''))) not between 10 and 500 then raise exception 'Report reason must be 10 to 500 characters'; end if;
 select s.host_id,s.status into v_host,v_status from public.moki_live_streams s where s.id=p_stream_id;
 if not found or v_status <> 'live' then raise exception 'LIVE stream is not active'; end if;
 if v_host=v_user then raise exception 'You cannot report your own LIVE'; end if;
 insert into public.moki_live_reports(stream_id,host_id,reporter_id,reason) values(p_stream_id,v_host,v_user,btrim(p_reason)) on conflict(stream_id,reporter_id) do nothing;
 return jsonb_build_object('ok',true,'submitted',found);
end $$;
create or replace function public.moki_admin_list_live_reports(p_status text default 'pending',p_limit integer default 100)
returns table(id uuid,stream_id uuid,host_id uuid,reporter_id uuid,reason text,status text,resolution_note text,reviewed_by uuid,reviewed_at timestamptz,created_at timestamptz)
language plpgsql security definer set search_path = ''
as $$
begin
 if auth.uid() is null or not exists(select 1 from public.moki_admins a where a.user_id=auth.uid()) then raise exception 'Admin access required'; end if;
 return query select r.id,r.stream_id,r.host_id,r.reporter_id,r.reason,r.status,r.resolution_note,r.reviewed_by,r.reviewed_at,r.created_at from public.moki_live_reports r where (p_status='all' or r.status=p_status) order by r.created_at desc limit greatest(1,least(coalesce(p_limit,100),200));
end $$;
create or replace function public.moki_admin_resolve_live_report(p_report_id uuid,p_status text,p_note text default null)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare v_count integer;
begin
 if auth.uid() is null or not exists(select 1 from public.moki_admins a where a.user_id=auth.uid()) then raise exception 'Admin access required'; end if;
 if p_status not in ('pending','reviewed','dismissed') then raise exception 'Invalid report status'; end if;
 update public.moki_live_reports set status=p_status,resolution_note=left(coalesce(p_note,''),500),reviewed_by=auth.uid(),reviewed_at=now() where id=p_report_id;
 get diagnostics v_count=row_count;
 if v_count=0 then raise exception 'LIVE report not found'; end if;
 return jsonb_build_object('ok',true,'status',p_status);
end $$;
revoke all on function public.moki_live_submit_report(uuid,text) from public,anon;
revoke all on function public.moki_admin_list_live_reports(text,integer) from public,anon;
revoke all on function public.moki_admin_resolve_live_report(uuid,text,text) from public,anon;
grant execute on function public.moki_live_submit_report(uuid,text) to authenticated;
grant execute on function public.moki_admin_list_live_reports(text,integer) to authenticated;
grant execute on function public.moki_admin_resolve_live_report(uuid,text,text) to authenticated;
