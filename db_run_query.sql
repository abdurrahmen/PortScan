-- ============================================================
-- PortScan — Full Supabase Database Setup
-- Copy and paste this entire file into the Supabase SQL Editor.
-- Safe to re-run: uses IF NOT EXISTS / CREATE OR REPLACE / DROP IF EXISTS.
-- Last updated: 2026-06-29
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
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name            TEXT NOT NULL,
  join_code       TEXT UNIQUE NOT NULL,
  mistral_api_key TEXT,
  groq_api_key    TEXT,
  timezone        TEXT NOT NULL DEFAULT 'Africa/Algiers',
  locale          TEXT NOT NULL DEFAULT 'fr_DZ',
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.members (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id         UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name               TEXT NOT NULL,
  role               TEXT NOT NULL CHECK (role IN ('boss','employee')),
  pin_hash           TEXT NOT NULL,
  avatar_color_index INT  NOT NULL DEFAULT 0,
  active             BOOLEAN NOT NULL DEFAULT true,
  phone              TEXT,
  push_token         TEXT,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_active_at     TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.vehicle_categories (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name        TEXT NOT NULL,
  keywords    TEXT[] DEFAULT '{}',
  color_index INT  NOT NULL DEFAULT 0,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (company_id, name)
);

CREATE TABLE IF NOT EXISTS public.member_categories (
  member_id   UUID NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  category_id UUID NOT NULL REFERENCES public.vehicle_categories(id) ON DELETE CASCADE,
  PRIMARY KEY (member_id, category_id)
);

CREATE TABLE IF NOT EXISTS public.vessels (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id            UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  name                  TEXT NOT NULL,
  source                TEXT NOT NULL DEFAULT 'manual'
                          CHECK (source IN ('manual','ai_import')),
  status                TEXT NOT NULL DEFAULT 'active'
                          CHECK (status IN ('active','completed','archived')),
  expected_old_vehicles INT  NOT NULL DEFAULT 0,
  found_old_vehicles    INT  NOT NULL DEFAULT 0,
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (company_id, name)
);

CREATE TABLE IF NOT EXISTS public.vehicles (
  vin                  TEXT NOT NULL,
  company_id           UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  vessel_id            UUID NOT NULL REFERENCES public.vessels(id) ON DELETE CASCADE,
  category_id          UUID REFERENCES public.vehicle_categories(id) ON DELETE SET NULL,
  model                TEXT,
  state                TEXT NOT NULL DEFAULT 'pending'
                         CHECK (state IN ('pending','found','done')),
  urgent               BOOLEAN NOT NULL DEFAULT false,
  found_by_member_id   UUID REFERENCES public.members(id),
  found_at             TIMESTAMPTZ,
  done_at              TIMESTAMPTZ,
  reserve_matched      BOOLEAN NOT NULL DEFAULT false,
  notes                TEXT,
  km                   INT,
  created_at           TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (vin, company_id)
);

CREATE TABLE IF NOT EXISTS public.reserve_inspections (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id      UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  vin             TEXT,
  type            TEXT NOT NULL CHECK (type IN ('recente','ancienne')),
  category_id     UUID REFERENCES public.vehicle_categories(id) ON DELETE SET NULL,
  model           TEXT,
  km              INT,
  notes           TEXT,
  photos          JSONB NOT NULL DEFAULT '{}'::jsonb,
  state           TEXT NOT NULL DEFAULT 'captured'
                    CHECK (state IN ('captured','matched','done')),
  matched_to_vin  TEXT,
  matched_at      TIMESTAMPTZ,
  member_id       UUID NOT NULL REFERENCES public.members(id),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.inspections (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  vin         TEXT,
  vessel_id   UUID REFERENCES public.vessels(id) ON DELETE SET NULL,
  type        TEXT NOT NULL CHECK (type IN ('recente','ancienne')),
  model       TEXT,
  km          INT,
  notes       TEXT,
  photos      JSONB NOT NULL DEFAULT '{}'::jsonb,
  member_id   UUID NOT NULL REFERENCES public.members(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.chat_channels (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  type        TEXT NOT NULL CHECK (type IN ('group','direct')),
  name        TEXT,
  member_a_id UUID REFERENCES public.members(id) ON DELETE CASCADE,
  member_b_id UUID REFERENCES public.members(id) ON DELETE CASCADE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE NULLS NOT DISTINCT (company_id, member_a_id, member_b_id)
);

CREATE TABLE IF NOT EXISTS public.chat_messages (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  channel_id  UUID NOT NULL REFERENCES public.chat_channels(id) ON DELETE CASCADE,
  sender_id   UUID NOT NULL REFERENCES public.members(id),
  text        TEXT NOT NULL,
  read_by     UUID[] DEFAULT '{}',
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ────────────────────────────────────────────────────────────
-- 3. FUTURE / AUDIT TABLES (not yet used in Flutter)
-- ────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.import_batches (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id     UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  member_id      UUID NOT NULL REFERENCES public.members(id),
  vessel_id      UUID REFERENCES public.vessels(id) ON DELETE SET NULL,
  source         TEXT NOT NULL DEFAULT 'ai_import'
                   CHECK (source IN ('ai_import','manual')),
  status         TEXT NOT NULL DEFAULT 'processing'
                   CHECK (status IN ('processing','review','completed','failed','cancelled')),
  file_count     INT  NOT NULL DEFAULT 0,
  vehicle_count  INT  NOT NULL DEFAULT 0,
  error_message  TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  completed_at   TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.import_files (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  batch_id     UUID NOT NULL REFERENCES public.import_batches(id) ON DELETE CASCADE,
  filename     TEXT NOT NULL,
  file_size    BIGINT,
  status       TEXT NOT NULL DEFAULT 'pending'
                 CHECK (status IN ('pending','processing','done','error')),
  error_message TEXT,
  vins_found   INT NOT NULL DEFAULT 0,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.audit_events (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id  UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  member_id   UUID REFERENCES public.members(id) ON DELETE SET NULL,
  action      TEXT NOT NULL,
  entity_type TEXT,
  entity_id   TEXT,
  metadata    JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.member_devices (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id    UUID NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  company_id   UUID NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  platform     TEXT NOT NULL CHECK (platform IN ('android','ios','web','desktop')),
  token        TEXT NOT NULL,
  device_name  TEXT,
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (member_id, token)
);

-- ────────────────────────────────────────────────────────────
-- 4. ADD COLUMNS TO EXISTING TABLES (safe for re-run)
-- ────────────────────────────────────────────────────────────

ALTER TABLE public.companies ADD COLUMN IF NOT EXISTS timezone TEXT NOT NULL DEFAULT 'Africa/Algiers';
ALTER TABLE public.companies ADD COLUMN IF NOT EXISTS locale   TEXT NOT NULL DEFAULT 'fr_DZ';
ALTER TABLE public.members   ADD COLUMN IF NOT EXISTS phone      TEXT;
ALTER TABLE public.members   ADD COLUMN IF NOT EXISTS push_token TEXT;
ALTER TABLE public.vehicles  ADD COLUMN IF NOT EXISTS notes      TEXT;
ALTER TABLE public.vehicles  ADD COLUMN IF NOT EXISTS km         INT;

-- ────────────────────────────────────────────────────────────
-- 5. INDEXES
-- ────────────────────────────────────────────────────────────

CREATE INDEX IF NOT EXISTS idx_members_company        ON public.members(company_id);
CREATE INDEX IF NOT EXISTS idx_members_active         ON public.members(company_id, active);

CREATE INDEX IF NOT EXISTS idx_categories_company     ON public.vehicle_categories(company_id);

CREATE INDEX IF NOT EXISTS idx_vessels_company        ON public.vessels(company_id);
CREATE INDEX IF NOT EXISTS idx_vessels_status         ON public.vessels(company_id, status);

CREATE INDEX IF NOT EXISTS idx_vehicles_company       ON public.vehicles(company_id);
CREATE INDEX IF NOT EXISTS idx_vehicles_vessel        ON public.vehicles(vessel_id);
CREATE INDEX IF NOT EXISTS idx_vehicles_state         ON public.vehicles(company_id, state);
CREATE INDEX IF NOT EXISTS idx_vehicles_urgent        ON public.vehicles(company_id, urgent) WHERE urgent = true;
CREATE INDEX IF NOT EXISTS idx_vehicles_category      ON public.vehicles(category_id);

CREATE INDEX IF NOT EXISTS idx_reserve_company        ON public.reserve_inspections(company_id);
CREATE INDEX IF NOT EXISTS idx_reserve_vin            ON public.reserve_inspections(company_id, vin) WHERE vin IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_reserve_state          ON public.reserve_inspections(company_id, state);
CREATE INDEX IF NOT EXISTS idx_reserve_member         ON public.reserve_inspections(member_id);

CREATE INDEX IF NOT EXISTS idx_inspections_company    ON public.inspections(company_id);
CREATE INDEX IF NOT EXISTS idx_inspections_member     ON public.inspections(member_id);
CREATE INDEX IF NOT EXISTS idx_inspections_vessel     ON public.inspections(vessel_id);
CREATE INDEX IF NOT EXISTS idx_inspections_vin        ON public.inspections(vin) WHERE vin IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_inspections_created    ON public.inspections(company_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_channels_company       ON public.chat_channels(company_id);
CREATE INDEX IF NOT EXISTS idx_messages_channel       ON public.chat_messages(channel_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_messages_sender        ON public.chat_messages(sender_id);

CREATE INDEX IF NOT EXISTS idx_import_batches_company ON public.import_batches(company_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_import_files_batch     ON public.import_files(batch_id);
CREATE INDEX IF NOT EXISTS idx_audit_company          ON public.audit_events(company_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_action           ON public.audit_events(company_id, action);
CREATE INDEX IF NOT EXISTS idx_devices_member         ON public.member_devices(member_id);

-- ────────────────────────────────────────────────────────────
-- 6. FUNCTIONS
-- ────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.set_member_pin(p_member_id UUID, p_pin TEXT)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  UPDATE public.members SET pin_hash = crypt(p_pin, gen_salt('bf')) WHERE id = p_member_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_member_pin(p_member_id UUID, p_pin TEXT)
RETURNS BOOLEAN LANGUAGE sql SECURITY DEFINER AS $$
  SELECT pin_hash = crypt(p_pin, pin_hash)
  FROM public.members WHERE id = p_member_id AND active = true;
$$;

CREATE OR REPLACE FUNCTION public.create_member(
  p_company_id UUID,
  p_name       TEXT,
  p_role       TEXT,
  p_pin        TEXT,
  p_avatar_idx INT DEFAULT 0
) RETURNS public.members LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE new_member public.members;
BEGIN
  INSERT INTO public.members (company_id, name, role, pin_hash, avatar_color_index)
  VALUES (p_company_id, p_name, p_role, crypt(p_pin, gen_salt('bf')), p_avatar_idx)
  RETURNING * INTO new_member;
  RETURN new_member;
END;
$$;

CREATE OR REPLACE FUNCTION public.generate_join_code()
RETURNS TEXT LANGUAGE sql AS $$
  SELECT upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6));
$$;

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

  INSERT INTO public.chat_channels (company_id, type, name)
  VALUES (v_company_id, 'group', 'Groupe Général');

  RETURN QUERY SELECT v_company_id, v_member_id, v_code;
END;
$$;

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

CREATE OR REPLACE FUNCTION public.match_reserve_on_import(
  p_company_id UUID,
  p_vins       TEXT[]
) RETURNS TABLE(vin TEXT, matched BOOLEAN, reserve_id UUID)
LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE
  v_vin TEXT;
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

CREATE OR REPLACE FUNCTION public.mark_messages_read(p_channel_id UUID, p_member_id UUID)
RETURNS void LANGUAGE sql SECURITY DEFINER AS $$
  UPDATE public.chat_messages
  SET read_by = array_append(read_by, p_member_id)
  WHERE channel_id = p_channel_id
    AND NOT (p_member_id = ANY(read_by));
$$;

CREATE OR REPLACE FUNCTION public.get_unread_count(p_company_id UUID, p_member_id UUID)
RETURNS INT LANGUAGE sql SECURITY DEFINER AS $$
  SELECT COUNT(*)::INT
  FROM public.chat_messages cm
  JOIN public.chat_channels cc ON cc.id = cm.channel_id
  WHERE cc.company_id = p_company_id
    AND NOT (p_member_id = ANY(cm.read_by))
    AND cm.sender_id != p_member_id;
$$;

-- Audit helper (future use)
CREATE OR REPLACE FUNCTION public.log_audit_event(
  p_company_id  UUID,
  p_member_id   UUID,
  p_action      TEXT,
  p_entity_type TEXT DEFAULT NULL,
  p_entity_id   TEXT DEFAULT NULL,
  p_metadata    JSONB DEFAULT '{}'::jsonb
) RETURNS UUID LANGUAGE plpgsql SECURITY DEFINER AS $$
DECLARE v_id UUID;
BEGIN
  INSERT INTO public.audit_events (company_id, member_id, action, entity_type, entity_id, metadata)
  VALUES (p_company_id, p_member_id, p_action, p_entity_type, p_entity_id, p_metadata)
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

-- ────────────────────────────────────────────────────────────
-- 7. VIEWS
-- ────────────────────────────────────────────────────────────

CREATE OR REPLACE VIEW public.vessel_progress AS
SELECT
  v.id,
  v.company_id,
  v.name,
  v.status,
  v.source,
  v.expected_old_vehicles,
  v.found_old_vehicles,
  COUNT(veh.vin)                                          AS total_recente,
  COUNT(veh.vin) FILTER (WHERE veh.state != 'pending')   AS found_recente,
  COUNT(veh.vin) FILTER (WHERE veh.state = 'done')       AS done_recente,
  COUNT(veh.vin) FILTER (WHERE veh.urgent AND veh.state = 'pending') AS urgent_pending,
  v.created_at
FROM public.vessels v
LEFT JOIN public.vehicles veh ON veh.vessel_id = v.id
GROUP BY v.id;

CREATE OR REPLACE VIEW public.daily_inspection_stats AS
SELECT
  company_id,
  DATE(created_at) AS day,
  COUNT(*)          AS total_inspections,
  COUNT(*) FILTER (WHERE type = 'recente')  AS recente_count,
  COUNT(*) FILTER (WHERE type = 'ancienne') AS ancienne_count
FROM public.inspections
GROUP BY company_id, DATE(created_at);

-- ────────────────────────────────────────────────────────────
-- 8. TRIGGERS
-- ────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.trg_inspection_after_insert()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.type = 'ancienne' AND NEW.vessel_id IS NOT NULL THEN
    UPDATE public.vessels
    SET found_old_vehicles = found_old_vehicles + 1
    WHERE id = NEW.vessel_id;
  ELSIF NEW.type = 'recente' AND NEW.vin IS NOT NULL THEN
    UPDATE public.vehicles
    SET state = 'found',
        found_by_member_id = NEW.member_id,
        found_at = NEW.created_at
    WHERE vin = NEW.vin
      AND company_id = NEW.company_id
      AND state = 'pending';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS inspections_after_insert ON public.inspections;
CREATE TRIGGER inspections_after_insert
AFTER INSERT ON public.inspections
FOR EACH ROW EXECUTE FUNCTION public.trg_inspection_after_insert();

CREATE OR REPLACE FUNCTION public.trg_inspection_after_delete()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.type = 'ancienne' AND OLD.vessel_id IS NOT NULL THEN
    UPDATE public.vessels
    SET found_old_vehicles = GREATEST(found_old_vehicles - 1, 0)
    WHERE id = OLD.vessel_id;
  ELSIF OLD.type = 'recente' AND OLD.vin IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.inspections
      WHERE vin = OLD.vin AND company_id = OLD.company_id AND id != OLD.id
    ) AND NOT EXISTS (
      SELECT 1 FROM public.reserve_inspections
      WHERE matched_to_vin = OLD.vin AND company_id = OLD.company_id AND state = 'matched'
    ) THEN
      UPDATE public.vehicles
      SET state = 'pending',
          found_by_member_id = NULL,
          found_at = NULL,
          reserve_matched = false
      WHERE vin = OLD.vin
        AND company_id = OLD.company_id
        AND state = 'found';
    END IF;
  END IF;
  RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS inspections_after_delete ON public.inspections;
CREATE TRIGGER inspections_after_delete
AFTER DELETE ON public.inspections
FOR EACH ROW EXECUTE FUNCTION public.trg_inspection_after_delete();

CREATE OR REPLACE FUNCTION public.trg_check_vessel_completion()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_pending_count INT;
  v_old_ok        BOOLEAN;
BEGIN
  SELECT COUNT(*) INTO v_pending_count
  FROM public.vehicles
  WHERE vessel_id = NEW.vessel_id AND state = 'pending';

  SELECT (found_old_vehicles >= expected_old_vehicles) INTO v_old_ok
  FROM public.vessels WHERE id = NEW.vessel_id;

  IF v_pending_count = 0 AND COALESCE(v_old_ok, true) THEN
    UPDATE public.vessels SET status = 'completed'
    WHERE id = NEW.vessel_id AND status = 'active';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS vehicles_state_change ON public.vehicles;
CREATE TRIGGER vehicles_state_change
AFTER UPDATE OF state ON public.vehicles
FOR EACH ROW EXECUTE FUNCTION public.trg_check_vessel_completion();

CREATE OR REPLACE FUNCTION public.trg_update_member_activity()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  UPDATE public.members SET last_active_at = now() WHERE id = NEW.member_id;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS inspections_update_activity ON public.inspections;
CREATE TRIGGER inspections_update_activity
AFTER INSERT ON public.inspections
FOR EACH ROW EXECUTE FUNCTION public.trg_update_member_activity();

-- ────────────────────────────────────────────────────────────
-- 8B. NOTIFICATION TRIGGERS
-- ────────────────────────────────────────────────────────────

-- Trigger 8B.1: Boss adds a new vehicle (vehicles INSERT)
CREATE OR REPLACE FUNCTION public.trg_vehicles_insert_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO public.notifications (company_id, type, title, body, data)
  VALUES (
    NEW.company_id,
    'new_vehicles',
    'Nouveau véhicule disponible',
    'Le véhicule avec VIN ' || NEW.vin || ' a été ajouté.',
    jsonb_build_object('vin', NEW.vin, 'vessel_id', NEW.vessel_id)
  );
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_vehicles_insert_notification ON public.vehicles;
CREATE TRIGGER trg_vehicles_insert_notification
  AFTER INSERT ON public.vehicles
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_vehicles_insert_notification_fn();


-- Trigger 8B.2: Boss flags a vehicle as alert (vehicles urgent flag update)
CREATE OR REPLACE FUNCTION public.trg_vehicles_update_urgent_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.urgent = true AND (OLD.urgent IS NULL OR OLD.urgent = false) THEN
    INSERT INTO public.notifications (company_id, type, title, body, data)
    VALUES (
      NEW.company_id,
      'urgent_flag',
      'Véhicule urgent',
      'Le véhicule avec VIN ' || NEW.vin || ' est marqué comme urgent !',
      jsonb_build_object('vin', NEW.vin, 'vessel_id', NEW.vessel_id)
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_vehicles_update_urgent_notification ON public.vehicles;
CREATE TRIGGER trg_vehicles_update_urgent_notification
  AFTER UPDATE OF urgent ON public.vehicles
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_vehicles_update_urgent_notification_fn();


-- Trigger 8B.3: Reserve item matched on import
CREATE OR REPLACE FUNCTION public.trg_reserve_matched_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.state = 'matched' AND (OLD.state IS NULL OR OLD.state = 'captured') THEN
    INSERT INTO public.notifications (company_id, recipient_member_id, type, title, body, data)
    VALUES (
      NEW.company_id,
      NEW.member_id,
      'reserve_matched',
      'Véhicule réserve associé',
      'Le véhicule avec VIN ' || NEW.vin || ' que vous avez capturé a été associé à un navire !',
      jsonb_build_object('reserve_id', NEW.id, 'vin', NEW.vin)
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_reserve_matched_notification ON public.reserve_inspections;
CREATE TRIGGER trg_reserve_matched_notification
  AFTER UPDATE OF state ON public.reserve_inspections
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_reserve_matched_notification_fn();


-- Trigger 8B.4: Employee adds a new vehicle to reserve list (reserve_inspections INSERT)
CREATE OR REPLACE FUNCTION public.trg_reserve_insert_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_member_name TEXT;
BEGIN
  SELECT name INTO v_member_name FROM public.members WHERE id = NEW.member_id;

  INSERT INTO public.notifications (company_id, type, title, body, data, sender_member_id)
  VALUES (
    NEW.company_id,
    'inspection_submitted',
    'Nouveau véhicule en réserve',
    COALESCE(v_member_name, 'Un employé') || ' a ajouté le véhicule avec VIN ' || COALESCE(NEW.vin, 'Inconnu') || ' à la réserve.',
    jsonb_build_object('reserve_id', NEW.id, 'vin', NEW.vin),
    NEW.member_id
  );
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_reserve_insert_notification ON public.reserve_inspections;
CREATE TRIGGER trg_reserve_insert_notification
  AFTER INSERT ON public.reserve_inspections
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_reserve_insert_notification_fn();


-- Trigger 8B.5: Vehicle state changes from any state to found or done
CREATE OR REPLACE FUNCTION public.trg_vehicles_state_change_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_member_name TEXT;
BEGIN
  IF NEW.state = 'found' AND (OLD.state IS NULL OR OLD.state != 'found') THEN
    IF NEW.found_by_member_id IS NOT NULL THEN
      SELECT name INTO v_member_name FROM public.members WHERE id = NEW.found_by_member_id;
    END IF;
    
    INSERT INTO public.notifications (company_id, type, title, body, data, sender_member_id)
    VALUES (
      NEW.company_id,
      'inspection_submitted',
      'Véhicule trouvé',
      COALESCE(v_member_name, 'Un employé') || ' a trouvé le véhicule avec VIN ' || NEW.vin || '.',
      jsonb_build_object('vin', NEW.vin, 'vessel_id', NEW.vessel_id),
      NEW.found_by_member_id
    );
  ELSIF NEW.state = 'done' AND (OLD.state IS NULL OR OLD.state != 'done') THEN
    INSERT INTO public.notifications (company_id, type, title, body, data)
    VALUES (
      NEW.company_id,
      'vehicle_done',
      'Véhicule terminé',
      'Le véhicule avec VIN ' || NEW.vin || ' a été marqué comme fait (terminé).',
      jsonb_build_object('vin', NEW.vin, 'vessel_id', NEW.vessel_id)
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_vehicles_state_change_notification ON public.vehicles;
CREATE TRIGGER trg_vehicles_state_change_notification
  AFTER UPDATE OF state ON public.vehicles
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_vehicles_state_change_notification_fn();


-- Trigger 8B.6: Inspections insert of type 'ancienne' (old vehicle inspected)
CREATE OR REPLACE FUNCTION public.trg_inspections_insert_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_member_name TEXT;
  v_vessel_name TEXT;
BEGIN
  IF NEW.type = 'ancienne' THEN
    SELECT name INTO v_member_name FROM public.members WHERE id = NEW.member_id;
    IF NEW.vessel_id IS NOT NULL THEN
      SELECT name INTO v_vessel_name FROM public.vessels WHERE id = NEW.vessel_id;
    END IF;

    INSERT INTO public.notifications (company_id, type, title, body, data, sender_member_id)
    VALUES (
      NEW.company_id,
      'inspection_submitted',
      'Véhicule ancien inspecté',
      COALESCE(v_member_name, 'Un employé') || ' a inspecté un véhicule ancien' || COALESCE(' sur le navire ' || v_vessel_name, '') || '.',
      jsonb_build_object('inspection_id', NEW.id, 'vessel_id', NEW.vessel_id),
      NEW.member_id
    );
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_inspections_insert_notification ON public.inspections;
CREATE TRIGGER trg_inspections_insert_notification
  AFTER INSERT ON public.inspections
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_inspections_insert_notification_fn();

-- ────────────────────────────────────────────────────────────
-- 8C. NEW TABLE: notification_reads (Per-user read tracking)
-- ────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.notification_reads (
  notification_id UUID NOT NULL REFERENCES public.notifications(id) ON DELETE CASCADE,
  member_id       UUID NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  read_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (notification_id, member_id)
);

ALTER TABLE public.notification_reads ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "authenticated_all" ON public.notification_reads;
CREATE POLICY "authenticated_all" ON public.notification_reads FOR ALL TO authenticated USING (true) WITH CHECK (true);

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.notification_reads;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;


-- ────────────────────────────────────────────────────────────
-- 8D. RPC FUNCTION: mark_all_notifications_read
-- ────────────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION public.mark_all_notifications_read(
  p_company_id UUID,
  p_member_id UUID
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  INSERT INTO public.notification_reads (notification_id, member_id)
  SELECT n.id, p_member_id
  FROM public.notifications n
  WHERE n.company_id = p_company_id
    AND (n.recipient_member_id IS NULL OR n.recipient_member_id = p_member_id)
  ON CONFLICT (notification_id, member_id) DO NOTHING;
END;
$$;



-- ────────────────────────────────────────────────────────────
-- 9. ROW LEVEL SECURITY
-- ────────────────────────────────────────────────────────────

ALTER TABLE public.companies           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.members             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vehicle_categories  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.member_categories   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vessels             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vehicles            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reserve_inspections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.inspections         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chat_channels       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chat_messages       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.import_batches      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.import_files        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_events        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.member_devices      ENABLE ROW LEVEL SECURITY;

-- Drop all existing policies in public schema (re-run safe)
DO $$ DECLARE r RECORD;
BEGIN
  FOR r IN SELECT tablename, policyname FROM pg_policies
           WHERE schemaname = 'public' LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON %I', r.policyname, r.tablename);
  END LOOP;
END $$;

-- Development policies: full access for authenticated users
-- TODO: tighten before production — scope by company_id
CREATE POLICY "authenticated_all" ON public.companies           FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.members             FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.vehicle_categories  FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.member_categories   FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.vessels             FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.vehicles            FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.reserve_inspections FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.inspections         FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.chat_channels       FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.chat_messages       FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.import_batches      FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.import_files        FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.audit_events        FOR ALL TO authenticated USING (true) WITH CHECK (true);
CREATE POLICY "authenticated_all" ON public.member_devices      FOR ALL TO authenticated USING (true) WITH CHECK (true);

-- ────────────────────────────────────────────────────────────
-- 10. REALTIME (idempotent — skips if already subscribed)
-- ────────────────────────────────────────────────────────────

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.vehicles;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.inspections;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.reserve_inspections;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.vessels;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.members;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.chat_messages;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.chat_channels;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.import_batches;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- ────────────────────────────────────────────────────────────
-- 11. STORAGE BUCKET
-- ────────────────────────────────────────────────────────────

INSERT INTO storage.buckets (id, name, public)
VALUES ('inspection-photos', 'inspection-photos', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "public_read_photos"   ON storage.objects;
DROP POLICY IF EXISTS "auth_upload_photos"   ON storage.objects;
DROP POLICY IF EXISTS "auth_delete_photos"   ON storage.objects;

CREATE POLICY "public_read_photos" ON storage.objects
  FOR SELECT USING (bucket_id = 'inspection-photos');

CREATE POLICY "auth_upload_photos" ON storage.objects
  FOR INSERT WITH CHECK (
    bucket_id = 'inspection-photos' AND auth.role() = 'authenticated'
  );

CREATE POLICY "auth_delete_photos" ON storage.objects
  FOR DELETE USING (
    bucket_id = 'inspection-photos' AND auth.role() = 'authenticated'
  );

-- ────────────────────────────────────────────────────────────
-- DONE — PortScan database ready.
-- See app_db_overview.md for table/RPC documentation.
-- ============================================================
