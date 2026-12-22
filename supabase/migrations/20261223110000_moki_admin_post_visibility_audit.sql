CREATE TABLE IF NOT EXISTS public.moki_post_moderation_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  post_id uuid NOT NULL REFERENCES public.posts(id) ON DELETE RESTRICT,
  admin_id uuid NOT NULL,
  action text NOT NULL CHECK (action IN ('hidden','restored')),
  note text,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.moki_post_moderation_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.moki_post_moderation_events FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.moki_admin_set_post_visibility(
  p_post_id uuid, p_hidden boolean, p_note text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_exists boolean;
  v_was_hidden boolean;
  v_note text := NULLIF(left(btrim(COALESCE(p_note,'')),500),'');
BEGIN
  IF v_uid IS NULL OR NOT EXISTS (SELECT 1 FROM public.moki_admins a WHERE a.user_id=v_uid) THEN
    RAISE EXCEPTION 'Admin access required' USING ERRCODE='42501';
  END IF;
  SELECT EXISTS(SELECT 1 FROM public.posts p WHERE p.id=p_post_id) INTO v_exists;
  IF NOT v_exists THEN RAISE EXCEPTION 'Post not found' USING ERRCODE='P0002'; END IF;
  SELECT EXISTS(SELECT 1 FROM public.moki_hidden_posts h WHERE h.post_id=p_post_id) INTO v_was_hidden;
  IF p_hidden THEN
    INSERT INTO public.moki_hidden_posts(post_id) VALUES(p_post_id) ON CONFLICT(post_id) DO NOTHING;
  ELSE
    DELETE FROM public.moki_hidden_posts WHERE post_id=p_post_id;
  END IF;
  IF v_was_hidden IS DISTINCT FROM p_hidden THEN
    INSERT INTO public.moki_post_moderation_events(post_id,admin_id,action,note)
    VALUES(p_post_id,v_uid,CASE WHEN p_hidden THEN 'hidden' ELSE 'restored' END,v_note);
  END IF;
  RETURN jsonb_build_object('ok',true,'hidden',p_hidden,'changed',v_was_hidden IS DISTINCT FROM p_hidden);
END; $$;

CREATE OR REPLACE FUNCTION public.moki_admin_list_reports(p_status text DEFAULT 'pending', p_limit integer DEFAULT 100)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid uuid := auth.uid(); v_result jsonb;
BEGIN
  IF v_uid IS NULL OR NOT EXISTS (SELECT 1 FROM public.moki_admins a WHERE a.user_id=v_uid) THEN
    RAISE EXCEPTION 'Admin access required' USING ERRCODE='42501';
  END IF;
  IF p_status NOT IN ('pending','reviewed','dismissed','all') THEN RAISE EXCEPTION 'Invalid report status'; END IF;
  SELECT COALESCE(jsonb_agg(to_jsonb(q) ORDER BY q.created_at DESC),'[]'::jsonb) INTO v_result
  FROM (
    SELECT r.reporter_id,r.post_id,r.reason,r.created_at,r.status,r.reviewed_by,r.reviewed_at,r.resolution_note,
      p.content AS post_content,p.media_url,p.media_type,p.user_id AS post_owner_id,
      (h.post_id IS NOT NULL) AS is_hidden,
      COALESCE(owner.display_name,owner.username,p.user_id::text) AS post_owner_name,
      COALESCE(reporter.display_name,reporter.username,r.reporter_id::text) AS reporter_name
    FROM public.moki_reports r
    LEFT JOIN public.posts p ON p.id=r.post_id
    LEFT JOIN public.moki_hidden_posts h ON h.post_id=p.id
    LEFT JOIN public.profiles owner ON owner.id=p.user_id
    LEFT JOIN public.profiles reporter ON reporter.id=r.reporter_id
    WHERE p_status='all' OR r.status=p_status
    ORDER BY r.created_at DESC LIMIT LEAST(GREATEST(COALESCE(p_limit,100),1),200)
  ) q;
  RETURN v_result;
END; $$;
REVOKE ALL ON FUNCTION public.moki_admin_set_post_visibility(uuid,boolean,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.moki_admin_set_post_visibility(uuid,boolean,text) TO authenticated;
REVOKE ALL ON FUNCTION public.moki_admin_list_reports(text,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.moki_admin_list_reports(text,integer) TO authenticated;
