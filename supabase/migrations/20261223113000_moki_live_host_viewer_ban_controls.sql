CREATE TABLE IF NOT EXISTS public.moki_live_stream_bans (
  stream_id uuid NOT NULL REFERENCES public.moki_live_streams(id) ON DELETE CASCADE,
  viewer_id uuid NOT NULL,
  host_id uuid NOT NULL,
  reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(stream_id,viewer_id)
);
ALTER TABLE public.moki_live_stream_bans ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.moki_live_stream_bans FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.moki_live_host_ban_viewer(
  p_stream_id uuid,p_viewer_id uuid,p_reason text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_uid uuid:=auth.uid(); v_host uuid; v_status text;
BEGIN
 IF v_uid IS NULL OR p_viewer_id IS NULL OR p_viewer_id=v_uid THEN
  RAISE EXCEPTION 'Invalid viewer' USING ERRCODE='22023';
 END IF;
 SELECT host_id,status INTO v_host,v_status FROM public.moki_live_streams WHERE id=p_stream_id FOR UPDATE;
 IF NOT FOUND OR v_host IS DISTINCT FROM v_uid OR v_status IS DISTINCT FROM 'live' THEN
  RAISE EXCEPTION 'Active host access required' USING ERRCODE='42501';
 END IF;
 INSERT INTO public.moki_live_stream_bans(stream_id,viewer_id,host_id,reason)
 VALUES(p_stream_id,p_viewer_id,v_uid,NULLIF(left(btrim(COALESCE(p_reason,'')),300),''))
 ON CONFLICT(stream_id,viewer_id) DO UPDATE SET reason=EXCLUDED.reason,created_at=now(),host_id=EXCLUDED.host_id;
 RETURN jsonb_build_object('ok',true,'banned',true);
END; $$;

CREATE OR REPLACE FUNCTION public.moki_live_is_viewer_banned(p_stream_id uuid,p_viewer_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_status text;
BEGIN
 IF auth.uid() IS NULL OR p_viewer_id IS DISTINCT FROM auth.uid() THEN
  RAISE EXCEPTION 'Viewer self-check only' USING ERRCODE='42501';
 END IF;
 SELECT status INTO v_status FROM public.moki_live_streams WHERE id=p_stream_id;
 IF v_status IS DISTINCT FROM 'live' THEN RETURN true; END IF;
 RETURN EXISTS(SELECT 1 FROM public.moki_live_stream_bans b WHERE b.stream_id=p_stream_id AND b.viewer_id=auth.uid());
END; $$;

REVOKE ALL ON FUNCTION public.moki_live_host_ban_viewer(uuid,uuid,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.moki_live_is_viewer_banned(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.moki_live_host_ban_viewer(uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.moki_live_is_viewer_banned(uuid,uuid) TO authenticated;
