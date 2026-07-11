-- ============================================================
-- PortScan — ADDITIVE MIGRATION: vehicle-list-notifications-reserve
-- Safe to run on a live database. Uses IF NOT EXISTS / CREATE OR REPLACE.
-- Does NOT drop or truncate any existing table, column, or RPC.
-- Run this AFTER db_fresh_schema.sql.
-- Last updated: 2025
-- ============================================================

-- ────────────────────────────────────────────────────────────
-- 1. ADD MISSING COLUMN ON EXISTING TABLE
-- ────────────────────────────────────────────────────────────

-- Ensure vehicles.transiteur is persisted (Flutter model already has it).
ALTER TABLE public.vehicles
  ADD COLUMN IF NOT EXISTS transiteur TEXT;

-- ────────────────────────────────────────────────────────────
-- 2. NEW TABLE: notifications
-- ────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.notifications (
  id                  UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id          UUID        NOT NULL
                        REFERENCES public.companies(id) ON DELETE CASCADE,
  recipient_member_id UUID        REFERENCES public.members(id) ON DELETE CASCADE,
  sender_member_id    UUID        REFERENCES public.members(id) ON DELETE SET NULL,
  type                TEXT        NOT NULL
                        CHECK (type IN (
                          'new_vehicles',
                          'urgent_flag',
                          'reserve_matched',
                          'vehicle_done',
                          'inspection_submitted',
                          'member_joined'
                        )),
  title               TEXT        NOT NULL,
  body                TEXT        NOT NULL,
  data                JSONB       NOT NULL DEFAULT '{}',
  read                BOOLEAN     NOT NULL DEFAULT false,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ────────────────────────────────────────────────────────────
-- 3. NEW TABLE: member_devices
-- ────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.member_devices (
  id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id   UUID        NOT NULL
                REFERENCES public.members(id) ON DELETE CASCADE,
  company_id  UUID        NOT NULL
                REFERENCES public.companies(id) ON DELETE CASCADE,
  fcm_token   TEXT        NOT NULL,
  platform    TEXT        NOT NULL,
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (member_id, fcm_token)
);

-- ────────────────────────────────────────────────────────────
-- 4. INDEXES
-- ────────────────────────────────────────────────────────────

-- notifications
CREATE INDEX IF NOT EXISTS idx_notifications_recipient
  ON public.notifications(company_id, recipient_member_id, read);

CREATE INDEX IF NOT EXISTS idx_notifications_created
  ON public.notifications(company_id, created_at DESC);

-- member_devices
CREATE INDEX IF NOT EXISTS idx_member_devices_member
  ON public.member_devices(member_id);

CREATE INDEX IF NOT EXISTS idx_member_devices_token
  ON public.member_devices(fcm_token);

-- ────────────────────────────────────────────────────────────
-- 5. ROW LEVEL SECURITY
-- ────────────────────────────────────────────────────────────

ALTER TABLE public.notifications  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.member_devices ENABLE ROW LEVEL SECURITY;

-- Drop existing policies first so the script is idempotent.
DROP POLICY IF EXISTS "allow_authenticated" ON public.notifications;
DROP POLICY IF EXISTS "allow_authenticated" ON public.member_devices;

CREATE POLICY "allow_authenticated" ON public.notifications
  FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);

CREATE POLICY "allow_authenticated" ON public.member_devices
  FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);

-- ────────────────────────────────────────────────────────────
-- 6. REALTIME PUBLICATION
-- ────────────────────────────────────────────────────────────

-- Add notifications to Realtime (idempotent — duplicate_object is silenced).
DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- ────────────────────────────────────────────────────────────
-- 7. DB TRIGGER: auto-match reserve on vehicle INSERT
-- ────────────────────────────────────────────────────────────

-- Trigger function: for each newly inserted vehicle, find the most recent
-- captured reserve_inspection with the same (vin, company_id) and
-- transition it to 'matched'. Only updates state = 'captured' rows
-- (idempotent — already-matched rows are never re-processed).
CREATE OR REPLACE FUNCTION public.trg_vehicle_insert_match_reserve_fn()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_reserve public.reserve_inspections%ROWTYPE;
BEGIN
  -- Case-insensitive VIN comparison; normalise to uppercase.
  SELECT *
  INTO v_reserve
  FROM public.reserve_inspections
  WHERE company_id = NEW.company_id
    AND upper(vin) = upper(NEW.vin)
    AND state = 'captured'
  ORDER BY created_at DESC
  LIMIT 1;

  IF FOUND THEN
    UPDATE public.reserve_inspections
    SET state          = 'matched',
        matched_to_vin = NEW.vin,
        matched_at     = now()
    WHERE id = v_reserve.id;
  END IF;

  RETURN NEW;
END;
$$;

-- Attach trigger (idempotent via DROP … IF EXISTS / CREATE).
DROP TRIGGER IF EXISTS trg_vehicle_insert_match_reserve ON public.vehicles;
CREATE TRIGGER trg_vehicle_insert_match_reserve
  AFTER INSERT ON public.vehicles
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_vehicle_insert_match_reserve_fn();

-- ============================================================
-- Migration applied successfully.
-- New objects:
--   Columns : vehicles.transiteur (IF NOT EXISTS)
--   Tables  : notifications, member_devices
--   Indexes : idx_notifications_recipient, idx_notifications_created,
--             idx_member_devices_member, idx_member_devices_token
--   Policies: allow_authenticated on notifications & member_devices
--   Realtime: notifications table added to supabase_realtime
--   Trigger : trg_vehicle_insert_match_reserve on public.vehicles
-- ============================================================

-- ────────────────────────────────────────────────────────────
-- 8. HELPER RPC: mark broadcast (null-recipient) notifications read
-- Called by SupabaseNotificationRepository.markAllRead() since
-- the Dart Supabase client has no .isNull() filter in this version.
-- ────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.mark_broadcast_notifications_read(
  p_company_id UUID
) RETURNS void LANGUAGE sql SECURITY DEFINER AS $$
  UPDATE public.notifications
  SET read = true
  WHERE company_id = p_company_id
    AND recipient_member_id IS NULL
    AND read = false;
$$;
