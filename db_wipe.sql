-- ============================================================
-- PortScan — FULL DATABASE WIPE
-- Paste this into the Supabase SQL Editor FIRST.
-- This drops everything in the public schema and resets storage.
-- ⚠️  ALL DATA WILL BE PERMANENTLY DELETED.
-- ============================================================

-- 1. Drop all triggers (must come before dropping functions)
DO $$ DECLARE r RECORD;
BEGIN
  FOR r IN
    SELECT trigger_name, event_object_table
    FROM information_schema.triggers
    WHERE trigger_schema = 'public'
  LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.%I CASCADE',
      r.trigger_name, r.event_object_table);
  END LOOP;
END $$;

-- 2. Drop all views
DO $$ DECLARE r RECORD;
BEGIN
  FOR r IN
    SELECT table_name FROM information_schema.views
    WHERE table_schema = 'public'
  LOOP
    EXECUTE format('DROP VIEW IF EXISTS public.%I CASCADE', r.table_name);
  END LOOP;
END $$;

-- 3. Drop all tables (CASCADE handles foreign keys automatically)
DO $$ DECLARE r RECORD;
BEGIN
  FOR r IN
    SELECT tablename FROM pg_tables
    WHERE schemaname = 'public'
  LOOP
    EXECUTE format('DROP TABLE IF EXISTS public.%I CASCADE', r.tablename);
  END LOOP;
END $$;

-- 4. Drop all functions in the public schema
DO $$ DECLARE r RECORD;
BEGIN
  FOR r IN
    SELECT routine_name, specific_name
    FROM information_schema.routines
    WHERE routine_schema = 'public' AND routine_type = 'FUNCTION'
  LOOP
    EXECUTE format('DROP FUNCTION IF EXISTS public.%I CASCADE', r.routine_name);
  END LOOP;
END $$;

-- 5. Drop all RLS policies (already gone with tables, but belt-and-suspenders)
DO $$ DECLARE r RECORD;
BEGIN
  FOR r IN SELECT tablename, policyname FROM pg_policies WHERE schemaname = 'public'
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', r.policyname, r.tablename);
  END LOOP;
END $$;

-- 6. Storage policies (these CAN be dropped via SQL)
DROP POLICY IF EXISTS "public_read_photos"  ON storage.objects;
DROP POLICY IF EXISTS "auth_upload_photos"  ON storage.objects;
DROP POLICY IF EXISTS "auth_delete_photos"  ON storage.objects;

-- NOTE: Storage objects and buckets cannot be deleted via SQL.
-- Supabase blocks direct DELETE on storage.objects and storage.buckets.
-- To clear the inspection-photos bucket:
--   Dashboard → Storage → inspection-photos → select all → Delete
-- Or just leave it — the fresh schema re-creates the bucket policies on top of
-- the existing bucket, which is safe (ON CONFLICT DO NOTHING).

-- Done. Public schema is now empty.
-- Run db_fresh_schema.sql next.
