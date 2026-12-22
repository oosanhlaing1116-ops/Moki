-- Moki security hardening
-- These functions are trigger-only and must not be callable as public RPC endpoints.
REVOKE EXECUTE ON FUNCTION public.moki_validate_group_message() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.moki_validate_message_reaction() FROM PUBLIC, anon, authenticated;
