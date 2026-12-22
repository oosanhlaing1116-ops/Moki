drop policy if exists moki_private_account_posts_guard on public.posts;
create policy moki_private_account_posts_guard
on public.posts
as restrictive
for select
to authenticated
using (
  user_id = (select auth.uid())
  or coalesce(
    (
      select (settings.preferences ->> 'private_account')::boolean
      from public.moki_user_settings settings
      where settings.user_id = posts.user_id
    ),
    false
  ) = false
  or exists (
    select 1
    from public.friendships f
    where f.status = 'accepted'
      and (
        (f.requester_id = (select auth.uid()) and f.addressee_id = posts.user_id)
        or
        (f.addressee_id = (select auth.uid()) and f.requester_id = posts.user_id)
      )
  )
);
