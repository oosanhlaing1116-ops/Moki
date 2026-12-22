do $$ begin
 if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='moki_groups') then execute 'alter publication supabase_realtime add table public.moki_groups'; end if;
 if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='moki_group_members') then execute 'alter publication supabase_realtime add table public.moki_group_members'; end if;
end $$;
