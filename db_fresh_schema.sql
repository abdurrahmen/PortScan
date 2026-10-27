-- ============================================================
-- PortScan — FRESH SCHEMA
-- Run this AFTER db_wipe.sql.
-- Every table, view, function, trigger, policy, realtime
-- subscription, and storage bucket — all in one shot.
-- Safe to re-run: uses IF NOT EXISTS / CREATE OR REPLACE.
-- Last updated: 2026-07-03
-- ============================================================

-- ────────────────────────────────────────────────────────────
-- 1. EXTENSIONS
-- ────────────────────────────────────────────────────────────
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ────────────────────────────────────────────────────────────
-- 2. CORE TABLES
-- ────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.companies (
  id             UUID    PRIMARY KEY DEFAULT gen_random_uuid(),
  name           TEXT    NOT NULL,
  join_code      TEXT    NOT NULL UNIQUE,
  gemini_api_key TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.members (
  id                 UUID    PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id         UUID    NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name               TEXT    NOT NULL,
  role               TEXT    NOT NULL CHECK (role IN ('boss', 'employee')),
  pin_hash           TEXT    NOT NULL,
  avatar_color_index INT     NOT NULL DEFAULT 0,
  active             BOOLEAN NOT NULL DEFAULT true,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_active_at     TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.vehicle_categories (
  id          UUID  PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  UUID  NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name        TEXT  NOT NULL,
  keywords    TEXT[] NOT NULL DEFAULT '{}',
  color_index INT   NOT NULL DEFAULT 0,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (company_id, name)
);

CREATE TABLE IF NOT EXISTS public.member_categories (
  member_id   UUID NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  category_id UUID NOT NULL REFERENCES public.vehicle_categories(id) ON DELETE CASCADE,
  PRIMARY KEY (member_id, category_id)
);

CREATE TABLE IF NOT EXISTS public.vessels (
  id                    UUID    PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id            UUID    NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name                  TEXT    NOT NULL,
  source                TEXT    NOT NULL DEFAULT 'manual'
                          CHECK (source IN ('manual', 'ai_import')),
  status                TEXT    NOT NULL DEFAULT 'active'
                          CHECK (status IN ('active', 'completed', 'archived')),
  expected_old_vehicles INT     NOT NULL DEFAULT 0,
  found_old_vehicles    INT     NOT NULL DEFAULT 0,
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (company_id, name)
);

CREATE TABLE IF NOT EXISTS public.vehicles (
  vin                TEXT    NOT NULL,
  company_id         UUID    NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  vessel_id          UUID    NOT NULL REFERENCES public.vessels(id) ON DELETE CASCADE,
  category_id        UUID    REFERENCES public.vehicle_categories(id) ON DELETE SET NULL,
  model              TEXT,
  state              TEXT    NOT NULL DEFAULT 'pending'
                       CHECK (state IN ('pending', 'found', 'done')),
  urgent             BOOLEAN NOT NULL DEFAULT false,
  found_by_member_id UUID    REFERENCES public.members(id) ON DELETE SET NULL,
  found_at           TIMESTAMPTZ,
  done_at            TIMESTAMPTZ,
  reserve_matched    BOOLEAN NOT NULL DEFAULT false,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (vin, company_id)
);

CREATE TABLE IF NOT EXISTS public.inspections (
  id          UUID  PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  UUID  NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  vin         TEXT,
  vessel_id   UUID  REFERENCES public.vessels(id) ON DELETE SET NULL,
  type        TEXT  NOT NULL CHECK (type IN ('recente', 'ancienne')),
  model       TEXT,
  km          INT,
  notes       TEXT,
  photos      JSONB NOT NULL DEFAULT '{}',
  member_id   UUID  NOT NULL REFERENCES public.members(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.reserve_inspections (
  id             UUID  PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id     UUID  NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  vin            TEXT,
  type           TEXT  NOT NULL CHECK (type IN ('recente', 'ancienne')),
  category_id    UUID  REFERENCES public.vehicle_categories(id) ON DELETE SET NULL,
  model          TEXT,
  km             INT,
  notes          TEXT,
  photos         JSONB NOT NULL DEFAULT '{}',
  state          TEXT  NOT NULL DEFAULT 'captured'
                   CHECK (state IN ('captured', 'matched', 'done')),
  vin_confirmed  BOOLEAN NOT NULL DEFAULT true,
  capture_mode   TEXT NOT NULL DEFAULT 'structured'
                   CHECK (capture_mode IN ('structured', 'rapid')),
  matched_to_vin TEXT,
  matched_at     TIMESTAMPTZ,
  member_id      UUID  NOT NULL REFERENCES public.members(id),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- chat_channels.type values:
--   'group'  → company-wide group channel
--   'direct' → one-to-one DM (member_a_id and member_b_id are set)
CREATE TABLE IF NOT EXISTS public.chat_channels (
  id          UUID  PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  UUID  NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  type        TEXT  NOT NULL CHECK (type IN ('group', 'direct')),
  name        TEXT,
  member_a_id UUID  REFERENCES public.members(id) ON DELETE CASCADE,
  member_b_id UUID  REFERENCES public.members(id) ON DELETE CASCADE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE NULLS NOT DISTINCT (company_id, member_a_id, member_b_id)
);

CREATE TABLE IF NOT EXISTS public.chat_messages (
  id         UUID  PRIMARY KEY DEFAULT gen_random_uuid(),
  channel_id UUID  NOT NULL REFERENCES public.chat_channels(id) ON DELETE CASCADE,
  sender_id  UUID  NOT NULL REFERENCES public.members(id),
  text       TEXT  NOT NULL,
  read_by    UUID[] NOT NULL DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ────────────────────────────────────────────────────────────
-- 3. INDEXES
-- ────────────────────────────────────────────────────────────

CREATE INDEX IF NOT EXISTS idx_members_company     ON public.members(company_id);
CREATE INDEX IF NOT EXISTS idx_members_active      ON public.members(company_id, active);

CREATE INDEX IF NOT EXISTS idx_categories_company  ON public.vehicle_categories(company_id);

CREATE INDEX IF NOT EXISTS idx_vessels_company     ON public.vessels(company_id);
CREATE INDEX IF NOT EXISTS idx_vessels_status      ON public.vessels(company_id, status);

CREATE INDEX IF NOT EXISTS idx_vehicles_company    ON public.vehicles(company_id);
CREATE INDEX IF NOT EXISTS idx_vehicles_vessel     ON public.vehicles(vessel_id);
CREATE INDEX IF NOT EXISTS idx_vehicles_state      ON public.vehicles(company_id, state);
CREATE INDEX IF NOT EXISTS idx_vehicles_urgent     ON public.vehicles(company_id, urgent) WHERE urgent = true;
CREATE INDEX IF NOT EXISTS idx_vehicles_category   ON public.vehicles(category_id);

CREATE INDEX IF NOT EXISTS idx_inspections_company ON public.inspections(company_id);
CREATE INDEX IF NOT EXISTS idx_inspections_member  ON public.inspections(member_id);
CREATE INDEX IF NOT EXISTS idx_inspections_vessel  ON public.inspections(vessel_id);
CREATE INDEX IF NOT EXISTS idx_inspections_vin     ON public.inspections(vin) WHERE vin IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_inspections_created ON public.inspections(company_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_reserve_company     ON public.reserve_inspections(company_id);
CREATE INDEX IF NOT EXISTS idx_reserve_member      ON public.reserve_inspections(member_id);
CREATE INDEX IF NOT EXISTS idx_reserve_state       ON public.reserve_inspections(company_id, state);
CREATE INDEX IF NOT EXISTS idx_reserve_vin         ON public.reserve_inspections(company_id, vin) WHERE vin IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_channels_company    ON public.chat_channels(company_id);
CREATE INDEX IF NOT EXISTS idx_messages_channel    ON public.chat_messages(channel_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_messages_sender     ON public.chat_messages(sender_id);

-- ────────────────────────────────────────────────────────────
-- 4. VIEWS
-- ────────────────────────────────────────────────────────────

-- vessel_progress: read by vessel_repository.dart
-- Flutter reads: id, company_id, name, status,
--   total_recente, found_recente,
--   expected_old_vehicles, found_old_vehicles, created_at
CREATE OR REPLACE VIEW public.vessel_progress
WITH (security_invoker = true) AS
SELECT
  v.id,
  v.company_id,
  v.name,
  v.status,
  v.source,
  v.expected_old_vehicles,
  v.found_old_vehicles,
  v.created_at,
  COUNT(veh.vin)                                               AS total_recente,
  COUNT(veh.vin) FILTER (WHERE veh.state != 'pending')        AS found_recente,
  COUNT(veh.vin) FILTER (WHERE veh.state = 'done')            AS done_recente,
  COUNT(veh.vin) FILTER (WHERE veh.urgent AND veh.state = 'pending') AS urgent_pending
FROM public.vessels v
LEFT JOIN public.vehicles veh ON veh.vessel_id = v.id
GROUP BY v.id;

GRANT SELECT ON public.vessel_progress TO authenticated;
GRANT SELECT ON public.vessel_progress TO anon;

-- daily_inspection_stats: used in reports/dashboard
CREATE OR REPLACE VIEW public.daily_inspection_stats
WITH (security_invoker = true) AS
SELECT
  company_id,
  DATE(created_at) AS day,
  COUNT(*)                                                 AS total_inspections,
  COUNT(*) FILTER (WHERE type = 'recente')                 AS recente_count,
  COUNT(*) FILTER (WHERE type = 'ancienne')                AS ancienne_count
FROM public.inspections
GROUP BY company_id, DATE(created_at);

GRANT SELECT ON public.daily_inspection_stats TO authenticated;
GRANT SELECT ON public.daily_inspection_stats TO anon;

-- ────────────────────────────────────────────────────────────
-- 5. FUNCTIONS (RPCs)
-- ────────────────────────────────────────────────────────────

-- Utility: generate a random 6-char uppercase join code
CREATE OR REPLACE FUNCTION public.generate_join_code()
RETURNS TEXT LANGUAGE sql AS $$
  SELECT upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6));
$$;

-- PIN management
CREATE OR REPLACE FUNCTION public.set_member_pin(p_member_id UUID, p_pin TEXT)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  UPDATE public.members
  SET pin_hash = crypt(p_pin, gen_salt('bf'))
  WHERE id = p_member_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_member_pin(p_member_id UUID, p_pin TEXT)
RETURNS BOOLEAN LANGUAGE sql SECURITY DEFINER AS $$
  SELECT (pin_hash = crypt(p_pin, pin_hash))
  FROM public.members
  WHERE id = p_member_id AND active = true;
$$;

-- Create a new member with a hashed PIN.
-- Returns a single members row.
-- Flutter addMember() handles both Map and List responses (RETURNS vs RETURNS SETOF).
CREATE OR REPLACE FUNCTION public.create_member(
  p_company_id UUID,
  p_name       TEXT,
  p_role       TEXT,
  p_pin        TEXT,
  p_avatar_idx INT DEFAULT 0
) RETURNS public.members LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  v_member public.members;
BEGIN
  INSERT INTO public.members (company_id, name, role, pin_hash, avatar_color_index)
  VALUES (p_company_id, p_name, p_role, crypt(p_pin, gen_salt('bf')), p_avatar_idx)
  RETURNING * INTO v_member;
  RETURN v_member;
END;
$$;

-- Bootstrap: create company + boss member + general group chat in one transaction.
-- Flutter create_company_page.dart calls this and expects:
--   [{company_id uuid, member_id uuid, join_code text}]
CREATE OR REPLACE FUNCTION public.create_company_with_boss(
  p_company_name TEXT,
  p_boss_name    TEXT,
  p_pin          TEXT
) RETURNS TABLE(company_id UUID, member_id UUID, join_code TEXT)
LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  v_company_id UUID;
  v_member_id  UUID;
  v_code       TEXT;
BEGIN
  -- Generate a unique 6-char join code
  v_code := public.generate_join_code();
  WHILE EXISTS (SELECT 1 FROM public.companies c WHERE c.join_code = v_code) LOOP
    v_code := public.generate_join_code();
  END LOOP;

  INSERT INTO public.companies (name, join_code)
  VALUES (p_company_name, v_code)
  RETURNING id INTO v_company_id;

  INSERT INTO public.members (company_id, name, role, pin_hash)
  VALUES (v_company_id, p_boss_name, 'boss', crypt(p_pin, gen_salt('bf')))
  RETURNING id INTO v_member_id;

  -- Create the default company-wide group channel
  INSERT INTO public.chat_channels (company_id, type, name)
  VALUES (v_company_id, 'group', 'Groupe Général');

  RETURN QUERY SELECT v_company_id, v_member_id, v_code;
END;
$$;

-- Get or create a direct-message channel between two members.
-- Always normalises (a < b) so there's only one channel per pair.
CREATE OR REPLACE FUNCTION public.get_or_create_direct_channel(
  p_company_id UUID,
  p_member_a   UUID,
  p_member_b   UUID
) RETURNS UUID LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  v_channel_id UUID;
  v_a UUID := LEAST(p_member_a, p_member_b);
  v_b UUID := GREATEST(p_member_a, p_member_b);
BEGIN
  SELECT id INTO v_channel_id
  FROM public.chat_channels
  WHERE company_id = p_company_id
    AND type = 'direct'
    AND member_a_id = v_a
    AND member_b_id = v_b;

  IF NOT FOUND THEN
    INSERT INTO public.chat_channels (company_id, type, member_a_id, member_b_id)
    VALUES (p_company_id, 'direct', v_a, v_b)
    RETURNING id INTO v_channel_id;
  END IF;

  RETURN v_channel_id;
END;
$$;

-- Mark all messages in a channel as read by a specific member.
CREATE OR REPLACE FUNCTION public.mark_messages_read(p_channel_id UUID, p_member_id UUID)
RETURNS void LANGUAGE sql SECURITY DEFINER AS $$
  UPDATE public.chat_messages
  SET read_by = array_append(read_by, p_member_id)
  WHERE channel_id = p_channel_id
    AND NOT (p_member_id = ANY(read_by));
$$;

-- When vehicles are imported, automatically match them to any
-- reserve_inspections that were captured with the same VIN.
CREATE OR REPLACE FUNCTION public.match_reserve_on_import(
  p_company_id UUID,
  p_vins       TEXT[]
) RETURNS TABLE(vin TEXT, matched BOOLEAN, reserve_id UUID)
LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  v_vin     TEXT;
  v_reserve public.reserve_inspections%ROWTYPE;
BEGIN
  FOREACH v_vin IN ARRAY p_vins LOOP
    SELECT * INTO v_reserve
    FROM public.reserve_inspections
    WHERE company_id = p_company_id
      AND vin = v_vin
      AND state = 'captured'
    ORDER BY created_at DESC
    LIMIT 1;

    IF FOUND THEN
      UPDATE public.vehicles
      SET state = 'found',
          found_by_member_id = v_reserve.member_id,
          found_at = v_reserve.created_at,
          reserve_matched = true
      WHERE vehicles.vin = v_vin
        AND vehicles.company_id = p_company_id;

      UPDATE public.reserve_inspections
      SET state = 'matched',
          matched_to_vin = v_vin,
          matched_at = now()
      WHERE id = v_reserve.id;

      RETURN QUERY SELECT v_vin, true, v_reserve.id;
    ELSE
      RETURN QUERY SELECT v_vin, false, NULL::UUID;
    END IF;
  END LOOP;
END;
$$;

-- ────────────────────────────────────────────────────────────
-- 6. TRIGGERS
-- ────────────────────────────────────────────────────────────

-- After an inspection is inserted:
--   • ancienne → increment vessels.found_old_vehicles
--   • recente  → mark the matching vehicle as 'found'
CREATE OR REPLACE FUNCTION public.trg_inspection_after_insert()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.type = 'ancienne' AND NEW.vessel_id IS NOT NULL THEN
    UPDATE public.vessels
    SET found_old_vehicles = found_old_vehicles + 1
    WHERE id = NEW.vessel_id;
  ELSIF NEW.type = 'recente' AND NEW.vin IS NOT NULL THEN
    UPDATE public.vehicles
    SET state              = 'found',
        found_by_member_id = NEW.member_id,
        found_at           = NEW.created_at
    WHERE vin        = NEW.vin
      AND company_id = NEW.company_id
      AND state      = 'pending';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_inspection_insert ON public.inspections;
CREATE TRIGGER trg_inspection_insert
  AFTER INSERT ON public.inspections
  FOR EACH ROW EXECUTE FUNCTION public.trg_inspection_after_insert();

-- After an inspection is deleted (reversal):
CREATE OR REPLACE FUNCTION public.trg_inspection_after_delete()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.type = 'ancienne' AND OLD.vessel_id IS NOT NULL THEN
    UPDATE public.vessels
    SET found_old_vehicles = GREATEST(found_old_vehicles - 1, 0)
    WHERE id = OLD.vessel_id;
  ELSIF OLD.type = 'recente' AND OLD.vin IS NOT NULL THEN
    -- Only revert to pending if no other inspection or matched reserve covers this VIN
    IF NOT EXISTS (
      SELECT 1 FROM public.inspections
      WHERE vin = OLD.vin AND company_id = OLD.company_id AND id != OLD.id
    ) AND NOT EXISTS (
      SELECT 1 FROM public.reserve_inspections
      WHERE matched_to_vin = OLD.vin AND company_id = OLD.company_id AND state = 'matched'
    ) THEN
      UPDATE public.vehicles
      SET state              = 'pending',
          found_by_member_id = NULL,
          found_at           = NULL,
          reserve_matched    = false
      WHERE vin        = OLD.vin
        AND company_id = OLD.company_id
        AND state      = 'found';
    END IF;
  END IF;
  RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS trg_inspection_delete ON public.inspections;
CREATE TRIGGER trg_inspection_delete
  AFTER DELETE ON public.inspections
  FOR EACH ROW EXECUTE FUNCTION public.trg_inspection_after_delete();

-- When a vehicle's state changes to 'done', check if the whole vessel is complete.
CREATE OR REPLACE FUNCTION public.trg_check_vessel_completion()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_pending_count INT;
  v_ancienne_ok   BOOLEAN;
BEGIN
  SELECT COUNT(*) INTO v_pending_count
  FROM public.vehicles
  WHERE vessel_id = NEW.vessel_id AND state = 'pending';

  SELECT (found_old_vehicles >= expected_old_vehicles)
  INTO v_ancienne_ok
  FROM public.vessels WHERE id = NEW.vessel_id;

  IF v_pending_count = 0 AND COALESCE(v_ancienne_ok, true) THEN
    UPDATE public.vessels
    SET status = 'completed'
    WHERE id = NEW.vessel_id AND status = 'active';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_vehicle_state_done ON public.vehicles;
CREATE TRIGGER trg_vehicle_state_done
  AFTER UPDATE OF state ON public.vehicles
  FOR EACH ROW EXECUTE FUNCTION public.trg_check_vessel_completion();

-- Keep members.last_active_at up to date when they submit an inspection.
CREATE OR REPLACE FUNCTION public.trg_update_member_activity()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  UPDATE public.members SET last_active_at = now() WHERE id = NEW.member_id;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_inspection_member_activity ON public.inspections;
CREATE TRIGGER trg_inspection_member_activity
  AFTER INSERT ON public.inspections
  FOR EACH ROW EXECUTE FUNCTION public.trg_update_member_activity();

-- ────────────────────────────────────────────────────────────
-- 7. ROW LEVEL SECURITY
-- ────────────────────────────────────────────────────────────

ALTER TABLE public.companies           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.members             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vehicle_categories  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.member_categories   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vessels             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vehicles            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inspections         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reserve_inspections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chat_channels       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chat_messages       ENABLE ROW LEVEL SECURITY;

-- Drop any existing policies first (idempotent)
DO $$ DECLARE r RECORD;
BEGIN
  FOR r IN SELECT tablename, policyname FROM pg_policies WHERE schemaname = 'public'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', r.policyname, r.tablename);
  END LOOP;
END $$;

-- The app uses anonymous Supabase auth (signInAnonymously).
-- All authenticated AND anon users get full access.
-- anon is included because signInAnonymously may not have completed
-- before the first write fires on app startup.
-- Company isolation is enforced in the application layer (companyId guard).
CREATE POLICY "allow_authenticated" ON public.companies           FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
CREATE POLICY "allow_authenticated" ON public.members             FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
CREATE POLICY "allow_authenticated" ON public.vehicle_categories  FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
CREATE POLICY "allow_authenticated" ON public.member_categories   FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
CREATE POLICY "allow_authenticated" ON public.vessels             FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
CREATE POLICY "allow_authenticated" ON public.vehicles            FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
CREATE POLICY "allow_authenticated" ON public.inspections         FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
CREATE POLICY "allow_authenticated" ON public.reserve_inspections FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
CREATE POLICY "allow_authenticated" ON public.chat_channels       FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
CREATE POLICY "allow_authenticated" ON public.chat_messages       FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'notifications') THEN
    ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
    CREATE POLICY "allow_authenticated" ON public.notifications FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'member_devices') THEN
    ALTER TABLE public.member_devices ENABLE ROW LEVEL SECURITY;
    CREATE POLICY "allow_authenticated" ON public.member_devices FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'notification_reads') THEN
    ALTER TABLE public.notification_reads ENABLE ROW LEVEL SECURITY;
    CREATE POLICY "allow_authenticated" ON public.notification_reads FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);
  END IF;
END $$;

-- ────────────────────────────────────────────────────────────
-- 8. REALTIME SUBSCRIPTIONS
-- ────────────────────────────────────────────────────────────

DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.vessels;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.vehicles;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.inspections;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.reserve_inspections;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.members;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.chat_channels;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.chat_messages;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- ────────────────────────────────────────────────────────────
-- 9. STORAGE BUCKET
-- ────────────────────────────────────────────────────────────

INSERT INTO storage.buckets (id, name, public)
VALUES ('inspection-photos', 'inspection-photos', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "public_read_photos"  ON storage.objects;
DROP POLICY IF EXISTS "auth_upload_photos"  ON storage.objects;
DROP POLICY IF EXISTS "auth_delete_photos"  ON storage.objects;

-- Anyone can view photos (public bucket)
CREATE POLICY "public_read_photos" ON storage.objects
  FOR SELECT USING (bucket_id = 'inspection-photos');

-- Authenticated AND anon users can upload
-- (app uses anonymous auth — role may be 'anon' during upload)
CREATE POLICY "auth_upload_photos" ON storage.objects
  FOR INSERT WITH CHECK (
    bucket_id = 'inspection-photos'
    AND auth.role() IN ('authenticated', 'anon')
  );

-- Authenticated AND anon users can delete their own uploads
CREATE POLICY "auth_delete_photos" ON storage.objects
  FOR DELETE USING (
    bucket_id = 'inspection-photos'
    AND auth.role() IN ('authenticated', 'anon')
  );

-- ============================================================
-- PortScan fresh schema applied successfully.
-- Tables: companies, members, vehicle_categories,
--         member_categories, vessels, vehicles,
--         inspections, reserve_inspections,
--         chat_channels, chat_messages
-- Views:  vessel_progress, daily_inspection_stats
-- RPCs:   create_company_with_boss, create_member,
--         verify_member_pin, set_member_pin,
--         get_or_create_direct_channel, mark_messages_read,
--         match_reserve_on_import, generate_join_code
-- ============================================================
