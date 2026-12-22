ALTER TABLE public.moki_reports
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS reviewed_by uuid,
  ADD COLUMN IF NOT EXISTS reviewed_at timestamptz,
  ADD COLUMN IF NOT EXISTS resolution_note text;

ALTER TABLE public.moki_reports DROP CONSTRAINT IF EXISTS moki_reports_status_check;
ALTER TABLE public.moki_reports ADD CONSTRAINT moki_reports_status_check
  CHECK (status IN ('pending','reviewed','dismissed'));

CREATE TABLE IF NOT EXISTS public.moki_report_review_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  reporter_id uuid NOT NULL,
  post_id uuid NOT NULL,
  admin_id uuid NOT NULL,
  old_status text NOT NULL,
  new_status text NOT NULL CHECK (new_status IN ('reviewed','dismissed','pending')),
  note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT moki_report_review_events_report_fk
    FOREIGN KEY (reporter_id, post_id)
    REFERENCES public.moki_reports(reporter_id, post_id) ON DELETE RESTRICT
);
ALTER TABLE public.moki_report_review_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.moki_report_review_events FROM anon, authenticated;
REVOKE ALL ON public.moki_reports FROM anon;
GRANT SELECT, INSERT ON public.moki_reports TO authenticated;

CREATE OR REPLACE FUNCTION public.moki_admin_list_reports(p_status text DEFAULT 'pending', p_limit integer DEFAULT 100)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid uuid := auth.uid(); v_result jsonb;
BEGIN
  IF v_uid IS NULL OR NOT EXISTS (SELECT 1 FROM public.moki_admins a WHERE a.user_id = v_uid) THEN
    RAISE EXCEPTION 'Admin access required' USING ERRCODE = '42501';
  END IF;
  IF p_status NOT IN ('pending','reviewed','dismissed','all') THEN RAISE EXCEPTION 'Invalid report status'; END IF;
  SELECT COALESCE(jsonb_agg(to_jsonb(q) ORDER BY q.created_at DESC), '[]'::jsonb) INTO v_result
  FROM (
    SELECT r.reporter_id,r.post_id,r.reason,r.created_at,r.status,r.reviewed_by,r.reviewed_at,r.resolution_note,
      p.content AS post_content,p.media_url,p.media_type,p.user_id AS post_owner_id,
      COALESCE(owner.display_name,owner.username,p.user_id::text) AS post_owner_name,
      COALESCE(reporter.display_name,reporter.username,r.reporter_id::text) AS reporter_name
    FROM public.moki_reports r
    LEFT JOIN public.posts p ON p.id=r.post_id
    LEFT JOIN public.profiles owner ON owner.id=p.user_id
    LEFT JOIN public.profiles reporter ON reporter.id=r.reporter_id
    WHERE p_status='all' OR r.status=p_status
    ORDER BY r.created_at DESC LIMIT LEAST(GREATEST(COALESCE(p_limit,100),1),200)
  ) q;
  RETURN v_result;
END; $$;

CREATE OR REPLACE FUNCTION public.moki_admin_review_report(p_reporter_id uuid,p_post_id uuid,p_status text,p_note text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid uuid := auth.uid(); v_old_status text; v_note text := NULLIF(left(btrim(COALESCE(p_note,'')),500),'');
BEGIN
  IF v_uid IS NULL OR NOT EXISTS (SELECT 1 FROM public.moki_admins a WHERE a.user_id=v_uid) THEN
    RAISE EXCEPTION 'Admin access required' USING ERRCODE = '42501';
  END IF;
  IF p_status NOT IN ('pending','reviewed','dismissed') THEN RAISE EXCEPTION 'Invalid report status'; END IF;
  SELECT status INTO v_old_status FROM public.moki_reports
    WHERE reporter_id=p_reporter_id AND post_id=p_post_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Report not found' USING ERRCODE = 'P0002'; END IF;
  UPDATE public.moki_reports SET status=p_status,reviewed_by=v_uid,reviewed_at=now(),resolution_note=v_note
    WHERE reporter_id=p_reporter_id AND post_id=p_post_id;
  INSERT INTO public.moki_report_review_events(reporter_id,post_id,admin_id,old_status,new_status,note)
    VALUES(p_reporter_id,p_post_id,v_uid,v_old_status,p_status,v_note);
  RETURN jsonb_build_object('ok',true,'status',p_status);
END; $$;

REVOKE ALL ON FUNCTION public.moki_admin_list_reports(text,integer) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.moki_admin_review_report(uuid,uuid,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.moki_admin_list_reports(text,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.moki_admin_review_report(uuid,uuid,text,text) TO authenticated;
