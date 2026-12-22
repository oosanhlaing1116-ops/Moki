begin;
create or replace function public.moki_test_send_gift(p_sender uuid,p_recipient uuid,p_code text,p_request uuid) returns uuid language plpgsql security invoker set search_path='' as $$
declare cost integer; existing public.moki_test_gift_events%rowtype; credited bigint;
begin
if p_sender is null or p_recipient is null or p_sender=p_recipient or p_request is null then raise exception 'Invalid gift'; end if;
if auth.uid() is not null and auth.uid() <> p_sender then raise exception 'Sender mismatch'; end if;
perform pg_advisory_xact_lock(hashtextextended(p_request::text,0));
select * into existing from public.moki_test_gift_events where id=p_request;
if found then
 if existing.sender_id=p_sender and existing.recipient_id=p_recipient and existing.gift_code=p_code then return p_request; end if;
 raise exception 'Request conflict';
end if;
select coin_cost into cost from public.moki_test_gift_catalog where code=p_code;
if cost is null then raise exception 'Unknown gift'; end if;
update public.moki_test_coin_wallets set balance=balance-cost where user_id=p_sender and balance>=cost;
if not found then raise exception 'Insufficient test coins'; end if;
insert into public.moki_test_gift_events(id,sender_id,recipient_id,gift_code,coin_cost) values(p_request,p_sender,p_recipient,p_code,cost);
credited := (cost::bigint*50)/100;
insert into public.moki_test_creator_diamonds(creator_id,diamonds) values(p_recipient,credited)
on conflict(creator_id) do update set diamonds=public.moki_test_creator_diamonds.diamonds+excluded.diamonds,updated_at=now();
insert into public.moki_test_diamond_ledger(gift_id,creator_id,diamonds) values(p_request,p_recipient,credited);
return p_request;
end; $$;
revoke all on function public.moki_test_send_gift(uuid,uuid,text,uuid) from public,anon,authenticated;
grant execute on function public.moki_test_send_gift(uuid,uuid,text,uuid) to service_role;
commit;