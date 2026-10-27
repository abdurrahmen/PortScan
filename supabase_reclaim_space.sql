-- ============================================================
-- PortScan — Supabase Space Diagnosis & Reclamation Script
-- ============================================================
-- NOTE: In PostgreSQL, VACUUM cannot be run inside a multi-statement
-- transaction block. Therefore, this script is split into:
--   PART 1: Data Cleanup & Storage Setup (Run together)
--   PART 2: Physical Space Reclamation (Run separately)
-- ============================================================

-- ============================================================
-- PART 1: DATA CLEANUP & STORAGE SETUP
-- (Select lines below and click RUN in Supabase SQL Editor)
-- ============================================================

-- 1.1 Purge Base64 image strings from table rows (keeps all VINs & records)
UPDATE public.inspections
SET photos = '{}'::jsonb
WHERE photos::text LIKE '%data:image/%';

UPDATE public.reserve_inspections
SET photos = '[]'::jsonb
WHERE photos::text LIKE '%data:image/%';

-- 1.2 Ensure 'inspection-photos' bucket exists and is public
INSERT INTO storage.buckets (id, name, public)
VALUES ('inspection-photos', 'inspection-photos', true)
ON CONFLICT (id) DO UPDATE SET public = true;

-- 1.3 Configure storage policies for Flutter app access
DROP POLICY IF EXISTS "public_read_photos"  ON storage.objects;
DROP POLICY IF EXISTS "auth_upload_photos"  ON storage.objects;
DROP POLICY IF EXISTS "auth_delete_photos"  ON storage.objects;

CREATE POLICY "public_read_photos" ON storage.objects
  FOR SELECT USING (bucket_id = 'inspection-photos');

CREATE POLICY "auth_upload_photos" ON storage.objects
  FOR INSERT WITH CHECK (
    bucket_id = 'inspection-photos'
    AND (auth.role() IN ('authenticated', 'anon') OR auth.role() IS NULL)
  );

CREATE POLICY "auth_delete_photos" ON storage.objects
  FOR DELETE USING (
    bucket_id = 'inspection-photos'
    AND (auth.role() IN ('authenticated', 'anon') OR auth.role() IS NULL)
  );


-- ============================================================
-- PART 2: RECLAIM PHYSICAL DISK SPACE
-- (Must be run as STANDALONE single lines, NOT in a batch)
-- ============================================================
-- In a NEW/BLANK tab, run each of these one at a time:

-- Line A:
-- VACUUM FULL public.inspections;

-- Line B:
-- VACUUM FULL public.reserve_inspections;

-- ============================================================
-- ALTERNATIVE TO PART 2 (IF CURRENT INSPECTIONS ARE TEST DATA):
-- If all inspections currently in the database are just test data,
-- you can run TRUNCATE instead. TRUNCATE works instantly inside
-- transactions and immediately frees 100% of the disk space:
--
-- TRUNCATE TABLE public.inspections CASCADE;
-- TRUNCATE TABLE public.reserve_inspections CASCADE;
-- ============================================================
