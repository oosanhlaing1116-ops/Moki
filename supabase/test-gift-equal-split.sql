begin;
create or replace view public.moki_test_gift_earnings with (security_invoker=true) as select id as gift_id, recipient_id, coin_cost, coin_cost::bigint*50 as creator_hundredths, coin_cost::bigint*50 as platform_hundredths, created_at from public.moki_test_gift_events;
revoke all on public.moki_test_gift_earnings from public,anon,authenticated;
grant select on public.moki_test_gift_earnings to service_role;
commit;