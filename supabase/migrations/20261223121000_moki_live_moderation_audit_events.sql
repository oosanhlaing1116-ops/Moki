CREATE TABLE IF NOT EXISTS public.moki_live_moderation_events(
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 stream_id uuid NOT NULL REFERENCES public.moki_live_streams(id) ON DELETE CASCADE,
 viewer_id uuid NOT NULL,
 host_id uuid NOT NULL,
 action text NOT NULL CHECK(action IN ('viewer_banned','viewer_muted')),
 details jsonb NOT NULL DEFAULT '{}'::jsonb,
 created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.moki_live_moderation_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.moki_live_moderation_events FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.moki_live_log_ban_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 INSERT INTO public.moki_live_moderation_events(stream_id,viewer_id,host_id,action,details)
 VALUES(NEW.stream_id,NEW.viewer_id,NEW.host_id,'viewer_banned',jsonb_build_object('reason',NEW.reason));
 RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION public.moki_live_log_mute_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 INSERT INTO public.moki_live_moderation_events(stream_id,viewer_id,host_id,action,details)
 VALUES(NEW.stream_id,NEW.viewer_id,NEW.host_id,'viewer_muted',jsonb_build_object('reason',NEW.reason,'muted_until',NEW.muted_until));
 RETURN NEW;
END; $$;

DROP TRIGGER IF EXISTS moki_live_ban_audit_trigger ON public.moki_live_stream_bans;
CREATE TRIGGER moki_live_ban_audit_trigger AFTER INSERT OR UPDATE ON public.moki_live_stream_bans
FOR EACH ROW EXECUTE FUNCTION public.moki_live_log_ban_event();
DROP TRIGGER IF EXISTS moki_live_mute_audit_trigger ON public.moki_live_stream_mutes;
CREATE TRIGGER moki_live_mute_audit_trigger AFTER INSERT OR UPDATE ON public.moki_live_stream_mutes
FOR EACH ROW EXECUTE FUNCTION public.moki_live_log_mute_event();

REVOKE ALL ON FUNCTION public.moki_live_log_ban_event() FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.moki_live_log_mute_event() FROM PUBLIC,anon,authenticated;
