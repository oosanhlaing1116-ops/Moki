DROP POLICY IF EXISTS moki_private_account_posts_guard ON public.posts;
CREATE POLICY moki_private_account_posts_guard ON public.posts
AS RESTRICTIVE FOR SELECT TO authenticated
USING (
  user_id = (SELECT auth.uid())
  OR COALESCE((
    SELECT (settings.preferences ->> 'private_account')::boolean
    FROM public.moki_user_settings AS settings
    WHERE settings.user_id = posts.user_id
  ), false) = false
  OR EXISTS (
    SELECT 1 FROM public.friendships AS f
    WHERE f.status = 'accepted'
      AND (
        (f.requester_id = (SELECT auth.uid()) AND f.addressee_id = posts.user_id)
        OR (f.addressee_id = (SELECT auth.uid()) AND f.requester_id = posts.user_id)
      )
  )
);