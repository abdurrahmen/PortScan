-- ════════════════════════════════════════════════════════════
-- PortScan — Notification Triggers & RLS Policies
-- Copy-paste this entire file into Supabase SQL Editor and run.
-- Safe to re-run (uses CREATE OR REPLACE + DROP TRIGGER IF EXISTS).
-- ════════════════════════════════════════════════════════════

-- 0. Ensure RLS policies exist on notifications
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "allow_authenticated"     ON public.notifications;
DROP POLICY IF EXISTS "allow_all_notifications" ON public.notifications;
DROP POLICY IF EXISTS "authenticated_all"       ON public.notifications;
CREATE POLICY "allow_all_notifications" ON public.notifications
  FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);

-- 1. Boss adds a new vehicle → broadcast notification
CREATE OR REPLACE FUNCTION public.trg_vehicles_insert_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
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


-- 2. Boss flags a vehicle as urgent/alert
CREATE OR REPLACE FUNCTION public.trg_vehicles_update_urgent_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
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


-- 3. Reserve item matched on import → targeted to employee
CREATE OR REPLACE FUNCTION public.trg_reserve_matched_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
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


-- 4. Employee adds a vehicle to reserve list
CREATE OR REPLACE FUNCTION public.trg_reserve_insert_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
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


-- 5. Vehicle state changes (from any state to found, or any → done)
CREATE OR REPLACE FUNCTION public.trg_vehicles_state_change_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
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


-- 6. Old vehicle inspection submitted
CREATE OR REPLACE FUNCTION public.trg_inspections_insert_notification_fn()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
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


-- 7. Per-user read tracking table
CREATE TABLE IF NOT EXISTS public.notification_reads (
  notification_id UUID NOT NULL REFERENCES public.notifications(id) ON DELETE CASCADE,
  member_id       UUID NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  read_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (notification_id, member_id)
);

ALTER TABLE public.notification_reads ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "authenticated_all"         ON public.notification_reads;
DROP POLICY IF EXISTS "allow_all_notification_reads" ON public.notification_reads;
CREATE POLICY "allow_all_notification_reads" ON public.notification_reads FOR ALL TO authenticated, anon USING (true) WITH CHECK (true);

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.notification_reads;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;


-- 8. RPC function to mark all notifications read for a member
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

-- ════════════════════════════════════════════════════════════
-- DONE — Triggers and reads table installed with SECURITY DEFINER.
-- ════════════════════════════════════════════════════════════
