-- Moki social app schema (additive; does not drop existing data)
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique,
  display_name text,
  avatar_url text,
  bio text,
  coins bigint not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.profiles add column if not exists display_name text;
alter table public.profiles add column if not exists avatar_url text;
alter table public.profiles add column if not exists bio text;
alter table public.profiles add column if not exists coins bigint not null default 0;
alter table public.profiles add column if not exists updated_at timestamptz not null default now();

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  content text not null default '',
  media_url text,
  media_type text,
  created_at timestamptz not null default now(),
  constraint posts_content_or_media check (length(trim(content)) > 0 or media_url is not null)
);
create table if not exists public.post_likes (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(post_id,user_id)
);
create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  content text not null check(length(trim(content)) > 0),
  created_at timestamptz not null default now()
);
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references auth.users(id) on delete cascade,
  addressee_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check(status in ('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  unique(requester_id,addressee_id),
  check(requester_id <> addressee_id)
);
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references auth.users(id) on delete cascade,
  receiver_id uuid not null references auth.users(id) on delete cascade,
  content text not null check(length(trim(content)) > 0),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  kind text not null,
  post_id uuid references public.posts(id) on delete cascade,
  friendship_id uuid references public.friendships(id) on delete cascade,
  message text not null default '',
  read_at timestamptz,
  created_at timestamptz not null default now()
);


-- Explicit profile relationships used by PostgREST embedded selects in the web app.
do $
begin
  if not exists (select 1 from pg_constraint where conname='posts_user_profile_fkey' and conrelid='public.posts'::regclass) then
    alter table public.posts add constraint posts_user_profile_fkey foreign key (user_id) references public.profiles(id) on delete cascade;
  end if;
  if not exists (select 1 from pg_constraint where conname='comments_user_profile_fkey' and conrelid='public.comments'::regclass) then
    alter table public.comments add constraint comments_user_profile_fkey foreign key (user_id) references public.profiles(id) on delete cascade;
  end if;
  if not exists (select 1 from pg_constraint where conname='friendships_requester_profile_fkey' and conrelid='public.friendships'::regclass) then
    alter table public.friendships add constraint friendships_requester_profile_fkey foreign key (requester_id) references public.profiles(id) on delete cascade;
  end if;
end $;

create index if not exists posts_created_idx on public.posts(created_at desc);
create index if not exists comments_post_idx on public.comments(post_id,created_at);
create index if not exists messages_pair_idx on public.messages(sender_id,receiver_id,created_at desc);
create index if not exists notifications_user_idx on public.notifications(user_id,created_at desc);
create index if not exists friendships_addressee_idx on public.friendships(addressee_id,status);

alter table public.profiles enable row level security;
alter table public.posts enable row level security;
alter table public.post_likes enable row level security;
alter table public.comments enable row level security;
alter table public.friendships enable row level security;
alter table public.messages enable row level security;
alter table public.notifications enable row level security;

drop policy if exists "profiles readable by signed in" on public.profiles;
create policy "profiles readable by signed in" on public.profiles for select to authenticated using (true);
drop policy if exists "users create own profile" on public.profiles;
create policy "users create own profile" on public.profiles for insert to authenticated with check ((select auth.uid())=id);
drop policy if exists "users update own profile" on public.profiles;
create policy "users update own profile" on public.profiles for update to authenticated using ((select auth.uid())=id) with check ((select auth.uid())=id);

drop policy if exists "posts readable by signed in" on public.posts;
create policy "posts readable by signed in" on public.posts for select to authenticated using (true);
drop policy if exists "users create own posts" on public.posts;
create policy "users create own posts" on public.posts for insert to authenticated with check ((select auth.uid())=user_id);
drop policy if exists "users update own posts" on public.posts;
create policy "users update own posts" on public.posts for update to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
drop policy if exists "users delete own posts" on public.posts;
create policy "users delete own posts" on public.posts for delete to authenticated using ((select auth.uid())=user_id);

drop policy if exists "likes readable by signed in" on public.post_likes;
create policy "likes readable by signed in" on public.post_likes for select to authenticated using (true);
drop policy if exists "users like as self" on public.post_likes;
create policy "users like as self" on public.post_likes for insert to authenticated with check ((select auth.uid())=user_id);
drop policy if exists "users unlike as self" on public.post_likes;
create policy "users unlike as self" on public.post_likes for delete to authenticated using ((select auth.uid())=user_id);

drop policy if exists "comments readable by signed in" on public.comments;
create policy "comments readable by signed in" on public.comments for select to authenticated using (true);
drop policy if exists "users comment as self" on public.comments;
create policy "users comment as self" on public.comments for insert to authenticated with check ((select auth.uid())=user_id);
drop policy if exists "users delete own comments" on public.comments;
create policy "users delete own comments" on public.comments for delete to authenticated using ((select auth.uid())=user_id);

drop policy if exists "friendships visible to participants" on public.friendships;
create policy "friendships visible to participants" on public.friendships for select to authenticated using ((select auth.uid())=requester_id or (select auth.uid())=addressee_id);
drop policy if exists "users send friend requests" on public.friendships;
create policy "users send friend requests" on public.friendships for insert to authenticated with check ((select auth.uid())=requester_id and status='pending');
drop policy if exists "recipient updates friend request" on public.friendships;
create policy "recipient updates friend request" on public.friendships for update to authenticated using ((select auth.uid())=addressee_id) with check ((select auth.uid())=addressee_id and status in ('accepted','declined'));
drop policy if exists "participants remove friendship" on public.friendships;
create policy "participants remove friendship" on public.friendships for delete to authenticated using ((select auth.uid())=requester_id or (select auth.uid())=addressee_id);

drop policy if exists "messages visible to participants" on public.messages;
create policy "messages visible to participants" on public.messages for select to authenticated using ((select auth.uid())=sender_id or (select auth.uid())=receiver_id);
drop policy if exists "sender creates own messages" on public.messages;
create policy "sender creates own messages" on public.messages for insert to authenticated with check ((select auth.uid())=sender_id);
drop policy if exists "receiver marks messages read" on public.messages;
create policy "receiver marks messages read" on public.messages for update to authenticated using ((select auth.uid())=receiver_id) with check ((select auth.uid())=receiver_id);

drop policy if exists "users read own notifications" on public.notifications;
create policy "users read own notifications" on public.notifications for select to authenticated using ((select auth.uid())=user_id);
drop policy if exists "users update own notifications" on public.notifications;
create policy "users update own notifications" on public.notifications for update to authenticated using ((select auth.uid())=user_id) with check ((select auth.uid())=user_id);
drop policy if exists "authenticated users create notifications" on public.notifications;
create policy "authenticated users create notifications" on public.notifications for insert to authenticated with check ((select auth.uid())=actor_id);

grant select,insert,update,delete on public.profiles,public.posts,public.post_likes,public.comments,public.friendships,public.messages,public.notifications to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('moki-media','moki-media',true,52428800,array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/webm'])
on conflict(id) do nothing;
drop policy if exists "Moki media public read" on storage.objects;
create policy "Moki media public read" on storage.objects for select using (bucket_id='moki-media');
drop policy if exists "Moki users upload own media" on storage.objects;
create policy "Moki users upload own media" on storage.objects for insert to authenticated with check (bucket_id='moki-media' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Moki users update own media" on storage.objects;
create policy "Moki users update own media" on storage.objects for update to authenticated using (bucket_id='moki-media' and owner_id=(select auth.uid())::text) with check (bucket_id='moki-media' and owner_id=(select auth.uid())::text);
