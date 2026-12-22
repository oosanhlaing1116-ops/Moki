ALTER TABLE public.moki_live_moderation_events DROP CONSTRAINT IF EXISTS moki_live_moderation_events_action_check;
ALTER TABLE public.moki_live_moderation_events ADD CONSTRAINT moki_live_moderation_events_action_check
 CHECK(action IN ('viewer_banned','viewer_muted','viewer_unmuted'));

CREATE OR REPLACE FUNCTION public.moki_live_log_unmute_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 INSERT INTO public.moki_live_moderation_events(stream_id,viewer_id,host_id,action,details)
 VALUES(OLD.stream_id,OLD.viewer_id,OLD.host_id,'viewer_unmuted',jsonb_build_object('reason','Mute removed by LIVE host'));
 RETURN OLD;
END; $$;

DROP TRIGGER IF EXISTS moki_live_unmute_audit_trigger ON public.moki_live_stream_mutes;
CREATE TRIGGER moki_live_unmute_audit_trigger AFTER DELETE ON public.moki_live_stream_mutes
FOR EACH ROW EXECUTE FUNCTION public.moki_live_log_unmute_event();

CREATE OR REPLACE FUNCTION public.moki_live_host_unmute_viewer(p_stream_id uuid,p_viewer_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_uid uuid:=auth.uid();v_host uuid;v_status text;v_deleted integer;
BEGIN
 IF v_uid IS NULL OR p_viewer_id IS NULL OR p_viewer_id=v_uid THEN
  RAISE EXCEPTION 'Invalid unmute request' USING ERRCODE='22023';
 END IF;
 SELECT host_id,status INTO v_host,v_status FROM public.moki_live_streams WHERE id=p_stream_id FOR UPDATE;
 IF NOT FOUND OR v_host IS DISTINCT FROM v_uid OR v_status IS DISTINCT FROM 'live' THEN
  RAISE EXCEPTION 'Active host access required' USING ERRCODE='42501';
 END IF;
 DELETE FROM public.moki_live_stream_mutes WHERE stream_id=p_stream_id AND viewer_id=p_viewer_id;
 GET DIAGNOSTICS v_deleted=ROW_COUNT;
 RETURN jsonb_build_object('ok',true,'unmuted',v_deleted>0);
END; $$;

CREATE OR REPLACE FUNCTION public.moki_live_host_list_moderation_events(p_stream_id uuid,p_limit integer DEFAULT 20)
RETURNS TABLE(id bigint,viewer_id uuid,action text,details jsonb,created_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_uid uuid:=auth.uid();v_host uuid;v_status text;
BEGIN
 IF v_uid IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT host_id,status INTO v_host,v_status FROM public.moki_live_streams WHERE id=p_stream_id;
 IF NOT FOUND OR v_host IS DISTINCT FROM v_uid THEN
  RAISE EXCEPTION 'Stream host access required' USING ERRCODE='42501';
 END IF;
 RETURN QUERY SELECT e.id,e.viewer_id,e.action,e.details,e.created_at
 FROM public.moki_live_moderation_events e WHERE e.stream_id=p_stream_id
 ORDER BY e.created_at DESC LIMIT greatest(1,least(COALESCE(p_limit,20),50));
END; $$;

REVOKE ALL ON FUNCTION public.moki_live_log_unmute_event() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.moki_live_host_unmute_viewer(uuid,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.moki_live_host_list_moderation_events(uuid,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.moki_live_host_unmute_viewer(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.moki_live_host_list_moderation_events(uuid,integer) TO authenticated;
