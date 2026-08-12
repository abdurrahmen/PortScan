-- ════════════════════════════════════════════════════════════
-- PortScan — Vessel Deduplication (Fuzzy Match)
-- Copy-paste this entire file into Supabase SQL Editor and run.
-- Safe to re-run (uses CREATE OR REPLACE + IF NOT EXISTS).
-- ════════════════════════════════════════════════════════════

-- Enable trigram matching extension
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- Vessel matching function: two-stage lookup
-- Stage 1: Exact match after normalizing prefixes, punctuation, and whitespace
-- Stage 2: Trigram similarity fallback (>0.6 threshold) for OCR/typo variance
CREATE OR REPLACE FUNCTION find_matching_vessel(
  p_company_id UUID,
  p_candidate_name TEXT
) RETURNS UUID LANGUAGE plpgsql AS $$
DECLARE
  v_normalized TEXT;
  v_match_id UUID;
BEGIN
  -- Normalize: uppercase, strip MV/M.V./SS prefixes, strip punctuation, collapse whitespace
  v_normalized := upper(trim(p_candidate_name));
  v_normalized := regexp_replace(v_normalized, '^(M\.?V\.?|S\.?S\.?)\s+', '', 'i');
  v_normalized := regexp_replace(v_normalized, '[^\w\s]', '', 'g');
  v_normalized := regexp_replace(v_normalized, '\s+', ' ', 'g');

  -- Stage 1: exact match after the same normalisation applied to existing vessels
  SELECT id INTO v_match_id
  FROM vessels
  WHERE company_id = p_company_id
    AND regexp_replace(
          regexp_replace(
            regexp_replace(upper(trim(name)), '^(M\.?V\.?|S\.?S\.?)\s+', '', 'i'),
            '[^\w\s]', '', 'g'
          ),
          '\s+', ' ', 'g'
        ) = v_normalized
  LIMIT 1;

  IF v_match_id IS NOT NULL THEN
    RETURN v_match_id;
  END IF;

  -- Stage 2: fuzzy similarity fallback for genuine typos/OCR variance
  SELECT id INTO v_match_id
  FROM vessels
  WHERE company_id = p_company_id
    AND similarity(name, p_candidate_name) > 0.6
  ORDER BY similarity(name, p_candidate_name) DESC
  LIMIT 1;

  RETURN v_match_id; -- NULL if genuinely no match — caller creates a new vessel
END;
$$;

-- ════════════════════════════════════════════════════════════
-- DONE — pg_trgm extension and find_matching_vessel function installed.
-- ════════════════════════════════════════════════════════════
