CREATE TABLE IF NOT EXISTS public.moki_live_stream_mutes(
 stream_id uuid NOT NULL REFERENCES public.moki_live_streams(id) ON DELETE CASCADE,
 viewer_id uuid NOT NULL,
 host_id uuid NOT NULL,
 muted_until timestamptz NOT NULL,
 reason text,
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(stream_id,viewer_id)
);
ALTER TABLE public.moki_live_stream_mutes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.moki_live_stream_mutes FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.moki_live_host_mute_viewer(
 p_stream_id uuid,p_viewer_id uuid,p_minutes integer DEFAULT 10,p_reason text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_uid uuid:=auth.uid();v_host uuid;v_status text;v_until timestamptz;
BEGIN
 IF v_uid IS NULL OR p_viewer_id IS NULL OR p_viewer_id=v_uid OR p_minutes NOT BETWEEN 1 AND 60 THEN
  RAISE EXCEPTION 'Invalid mute request' USING ERRCODE='22023';
 END IF;
 SELECT host_id,status INTO v_host,v_status FROM public.moki_live_streams WHERE id=p_stream_id FOR UPDATE;
 IF NOT FOUND OR v_host IS DISTINCT FROM v_uid OR v_status IS DISTINCT FROM 'live' THEN
  RAISE EXCEPTION 'Active host access required' USING ERRCODE='42501';
 END IF;
 v_until:=now()+make_interval(mins=>p_minutes);
 INSERT INTO public.moki_live_stream_mutes(stream_id,viewer_id,host_id,muted_until,reason)
 VALUES(p_stream_id,p_viewer_id,v_uid,v_until,NULLIF(left(btrim(COALESCE(p_reason,'')),300),''))
 ON CONFLICT(stream_id,viewer_id) DO UPDATE SET host_id=EXCLUDED.host_id,muted_until=EXCLUDED.muted_until,reason=EXCLUDED.reason,created_at=now();
 RETURN jsonb_build_object('ok',true,'muted_until',v_until);
END; $$;

CREATE OR REPLACE FUNCTION public.moki_live_is_viewer_muted(p_stream_id uuid,p_viewer_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_uid uuid:=auth.uid();v_host uuid;v_status text;
BEGIN
 IF v_uid IS NULL OR p_viewer_id IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT host_id,status INTO v_host,v_status FROM public.moki_live_streams WHERE id=p_stream_id;
 IF NOT FOUND THEN RETURN true; END IF;
 IF v_uid IS DISTINCT FROM p_viewer_id AND v_uid IS DISTINCT FROM v_host THEN
  RAISE EXCEPTION 'Host or viewer access required' USING ERRCODE='42501';
 END IF;
 IF v_status IS DISTINCT FROM 'live' THEN RETURN true; END IF;
 RETURN EXISTS(SELECT 1 FROM public.moki_live_stream_mutes m WHERE m.stream_id=p_stream_id AND m.viewer_id=p_viewer_id AND m.muted_until>now());
END; $$;

REVOKE ALL ON FUNCTION public.moki_live_host_mute_viewer(uuid,uuid,integer,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.moki_live_is_viewer_muted(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.moki_live_host_mute_viewer(uuid,uuid,integer,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.moki_live_is_viewer_muted(uuid,uuid) TO authenticated;
