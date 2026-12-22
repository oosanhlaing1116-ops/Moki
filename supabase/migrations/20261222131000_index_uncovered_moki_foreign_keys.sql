CREATE INDEX IF NOT EXISTS moki_close_friends_friend_id_idx ON public.moki_close_friends (friend_id);
CREATE INDEX IF NOT EXISTS moki_live_signals_sender_id_idx ON public.moki_live_signals (sender_id);
CREATE INDEX IF NOT EXISTS moki_live_signals_stream_id_idx ON public.moki_live_signals (stream_id);
CREATE INDEX IF NOT EXISTS moki_live_streams_host_id_idx ON public.moki_live_streams (host_id);