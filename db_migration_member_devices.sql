-- Create member_devices table to store FCM tokens
CREATE TABLE IF NOT EXISTS public.member_devices (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id   UUID NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  fcm_token   TEXT NOT NULL,
  platform    TEXT NOT NULL CHECK (platform IN ('android', 'ios', 'web')),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (member_id, fcm_token)
);

ALTER TABLE public.member_devices ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "authenticated_all" ON public.member_devices;
CREATE POLICY "authenticated_all" ON public.member_devices FOR ALL USING (true) WITH CHECK (true);
