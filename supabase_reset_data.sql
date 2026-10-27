-- ============================================================
-- PortScan — Clean Operational Data (Keep Companies & Staff)
-- ============================================================
-- This script deletes all operational data (vehicles, vessels,
-- inspections, reserve, messages, notifications) while keeping:
--   ✓ Companies (companies)
--   ✓ Staff / Team members (members)
--   ✓ Categories & Staff assignments (vehicle_categories, member_categories)
--   ✓ Group chat channels (Groupe Général)
-- ============================================================

DO $$ 
DECLARE 
    tbl text;
    tbls text[] := ARRAY[
        'inspections',
        'reserve_inspections',
        'vehicles',
        'vessels',
        'chat_messages',
        'notifications',
        'notification_reads',
        'import_files',
        'import_batches',
        'audit_events'
    ];
BEGIN
    FOREACH tbl IN ARRAY tbls LOOP
        IF EXISTS (
            SELECT 1 FROM information_schema.tables 
            WHERE table_schema = 'public' AND table_name = tbl
        ) THEN
            EXECUTE format('TRUNCATE TABLE public.%I CASCADE', tbl);
        END IF;
    END LOOP;
END $$;

-- Clean up direct 1-on-1 chat channels, keeping the general group chat ('Groupe Général')
DELETE FROM public.chat_channels WHERE type = 'direct';

-- ------------------------------------------------------------
-- Verification: Display remaining row counts
-- ------------------------------------------------------------
SELECT 
    'companies (KEPT)' AS entity, COUNT(*) AS count FROM public.companies
UNION ALL
SELECT 'members / staff (KEPT)', COUNT(*) FROM public.members
UNION ALL
SELECT 'categories (KEPT)', COUNT(*) FROM public.vehicle_categories
UNION ALL
SELECT 'group channels (KEPT)', COUNT(*) FROM public.chat_channels
UNION ALL
SELECT 'vessels (CLEARED)', COUNT(*) FROM public.vessels
UNION ALL
SELECT 'vehicles (CLEARED)', COUNT(*) FROM public.vehicles
UNION ALL
SELECT 'inspections (CLEARED)', COUNT(*) FROM public.inspections
UNION ALL
SELECT 'reserve (CLEARED)', COUNT(*) FROM public.reserve_inspections
UNION ALL
SELECT 'chat messages (CLEARED)', COUNT(*) FROM public.chat_messages;
