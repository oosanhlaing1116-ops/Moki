CREATE OR REPLACE FUNCTION public.moki_live_is_viewer_banned(p_stream_id uuid,p_viewer_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_status text; v_host uuid; v_uid uuid:=auth.uid();
BEGIN
 IF v_uid IS NULL OR p_viewer_id IS NULL THEN
  RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
 END IF;
 SELECT host_id,status INTO v_host,v_status FROM public.moki_live_streams WHERE id=p_stream_id;
 IF NOT FOUND THEN RETURN true; END IF;
 IF v_uid IS DISTINCT FROM p_viewer_id AND v_uid IS DISTINCT FROM v_host THEN
  RAISE EXCEPTION 'Host or viewer access required' USING ERRCODE='42501';
 END IF;
 IF v_status IS DISTINCT FROM 'live' THEN RETURN true; END IF;
 RETURN EXISTS(SELECT 1 FROM public.moki_live_stream_bans b WHERE b.stream_id=p_stream_id AND b.viewer_id=p_viewer_id);
END; $$;
REVOKE ALL ON FUNCTION public.moki_live_is_viewer_banned(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.moki_live_is_viewer_banned(uuid,uuid) TO authenticated;
