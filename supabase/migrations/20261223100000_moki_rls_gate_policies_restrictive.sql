-- Convert generic account-status and block-filter gate policies to RESTRICTIVE.
-- PostgreSQL combines permissive policies with OR. These policies are intended
-- to be additional safety gates, so they must be combined with ownership/member
-- policies using AND instead of granting access on their own.
DO $$
DECLARE
  p record;
  v_sql text;
BEGIN
  FOR p IN
    SELECT schemaname, tablename, policyname, cmd, roles, qual, with_check
    FROM pg_policies
    WHERE schemaname = 'public'
      AND policyname IN (
        'moki_active_account_required',
        'moki_permanent_users_only',
        'moki_favorites_active_account_required',
        'moki_favorites_permanent_users_only',
        'moki_watch_history_active_account_required',
        'moki_watch_history_permanent_users_only',
        'moki_group_reads_block_filter'
      )
  LOOP
    EXECUTE format('DROP POLICY %I ON %I.%I', p.policyname, p.schemaname, p.tablename);
    v_sql := format(
      'CREATE POLICY %I ON %I.%I AS RESTRICTIVE FOR %s TO %s',
      p.policyname, p.schemaname, p.tablename, p.cmd,
      array_to_string(p.roles, ', ')
    );
    IF p.qual IS NOT NULL THEN
      v_sql := v_sql || format(' USING (%s)', p.qual);
    END IF;
    IF p.with_check IS NOT NULL THEN
      v_sql := v_sql || format(' WITH CHECK (%s)', p.with_check);
    END IF;
    EXECUTE v_sql;
  END LOOP;
END
$$;
