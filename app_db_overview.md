# PortScan — Database Overview (AI Agent Reference)

> **Purpose:** Help AI agents understand the Supabase PostgreSQL schema, relationships, RPCs, and how Flutter repositories map to tables. Run `db_run_query.sql` in the Supabase SQL Editor to create everything from scratch.

---

## 1. Architecture Summary

| Aspect | Detail |
|--------|--------|
| Database | PostgreSQL via Supabase |
| Auth | Anonymous Supabase Auth + PIN-based member identity (not Supabase user profiles) |
| Multi-tenancy | All data scoped by `company_id` |
| Realtime | Enabled on vehicles, inspections, reserve_inspections, vessels, members, chat_* |
| Storage | Bucket `inspection-photos` — path `{companyId}/{inspectionId}/{photoKey}.jpg` |
| Security | RLS enabled on all tables; current policies are permissive for development |

**Identity model:** The app stores `company_id` + `member_id` in secure local storage after PIN verification. Supabase anonymous JWT satisfies RLS `authenticated` role. Member PINs are hashed with `pgcrypto` `crypt()` — never stored or compared client-side.

---

## 2. Entity Relationship Diagram

```
companies
  ├── members ──────────────┬── member_categories ── vehicle_categories
  │                         │
  ├── vessels ──────────────┼── vehicles (PK: vin + company_id)
  │                         │
  ├── reserve_inspections ──┤
  ├── inspections ──────────┤
  ├── chat_channels ────────┴── chat_messages
  ├── import_batches ─────── import_files
  ├── audit_events
  └── member_devices

Views: vessel_progress, daily_inspection_stats
```

---

## 3. Core Tables

### `companies`
Tenant root. One row per logistics company.

| Column | Type | Notes |
|--------|------|-------|
| `id` | UUID PK | |
| `name` | TEXT | Company display name |
| `join_code` | TEXT UNIQUE | 6-char code for employees to join |
| `mistral_api_key` | TEXT | Optional per-company override |
| `groq_api_key` | TEXT | Optional per-company override |
| `timezone` | TEXT | Default `Africa/Algiers` |
| `locale` | TEXT | Default `fr_DZ` |
| `created_at` | TIMESTAMPTZ | |

### `members`
Team members (boss or employee).

| Column | Type | Notes |
|--------|------|-------|
| `id` | UUID PK | Referenced by Flutter `sessionProvider.memberId` |
| `company_id` | UUID FK | |
| `name` | TEXT | |
| `role` | TEXT | `'boss'` or `'employee'` |
| `pin_hash` | TEXT | bcrypt via `crypt()` |
| `avatar_color_index` | INT | 0–5, maps to `AppColors.categoryBg` |
| `active` | BOOLEAN | Deactivated members cannot log in |
| `phone` | TEXT | Future: SMS contact |
| `push_token` | TEXT | Legacy; prefer `member_devices` |
| `last_active_at` | TIMESTAMPTZ | Updated by inspection trigger |

### `vehicle_categories`
Vehicle type groupings (e.g. "SUV", "Berline") with keyword matching for AI import.

| Column | Type | Notes |
|--------|------|-------|
| `keywords` | TEXT[] | Used by Groq import to suggest category |
| `color_index` | INT | UI badge color |

### `member_categories`
Many-to-many: which categories each employee is assigned to inspect.

### `vessels`
Ships arriving at port.

| Column | Type | Notes |
|--------|------|-------|
| `name` | TEXT | UNIQUE per company |
| `source` | TEXT | `'manual'` or `'ai_import'` |
| `status` | TEXT | `'active'`, `'completed'`, `'archived'` |
| `expected_old_vehicles` | INT | Boss-set quota for ancienne vehicles |
| `found_old_vehicles` | INT | Incremented by inspection trigger |

**Auto-completion:** Trigger `trg_check_vessel_completion` sets status to `'completed'` when all recente vehicles are non-pending AND ancienne quota is met.

### `vehicles`
Récente vehicles with 17-char VIN. Composite PK `(vin, company_id)`.

| Column | Type | Notes |
|--------|------|-------|
| `state` | TEXT | `'pending'`, `'found'`, `'done'` |
| `urgent` | BOOLEAN | Boss flag, pins to list top |
| `found_by_member_id` | UUID FK | Set when employee finds vehicle |
| `found_at` | TIMESTAMPTZ | |
| `done_at` | TIMESTAMPTZ | Set when boss marks Fait |
| `reserve_matched` | BOOLEAN | True if promoted from Réserve |
| `notes` | TEXT | Optional boss/employee notes |
| `km` | INT | Optional, for edge cases |

**Note:** Ancienne vehicles are NOT stored here — they are tracked via `inspections` + vessel counters.

### `reserve_inspections`
Employee pre-captures (Réserve inventory).

| Column | Type | Notes |
|--------|------|-------|
| `type` | TEXT | `'recente'` or `'ancienne'` |
| `vin` | TEXT | Nullable for ancienne |
| `photos` | JSONB | Keys: `plaque`, `chassis`, `avant`, `arriere`, `compteur` |
| `state` | TEXT | `'captured'`, `'matched'`, `'done'` |
| `matched_to_vin` | TEXT | Set by `match_reserve_on_import` |

### `inspections`
Completed field inspections (both types).

| Column | Type | Notes |
|--------|------|-------|
| `vin` | TEXT | Required for recente, null for ancienne |
| `vessel_id` | UUID FK | Links ancienne to vessel |
| `photos` | JSONB | Same keys as reserve |
| `km` | INT | Required for ancienne |

**Triggers:**
- `inspections_after_insert` — marks vehicle found (recente) or increments ancienne counter
- `inspections_after_delete` — reverses state changes
- `inspections_update_activity` — updates member `last_active_at`

---

## 4. Chat Tables

### `chat_channels`
| Column | Type | Notes |
|--------|------|-------|
| `type` | TEXT | `'group'` or `'direct'` |
| `name` | TEXT | Group name; null for DMs |
| `member_a_id`, `member_b_id` | UUID | Direct channels only; ordered LEAST/GREATEST |

Unique constraint on `(company_id, member_a_id, member_b_id)` with NULLS NOT DISTINCT.

### `chat_messages`
| Column | Type | Notes |
|--------|------|-------|
| `text` | TEXT | Message content |
| `read_by` | UUID[] | Append-only via `mark_messages_read` RPC |
| `sender_id` | UUID FK | |

---

## 5. Future / Audit Tables

### `import_batches`
Tracks AI import sessions (not yet wired in Flutter).

| Column | Type | Notes |
|--------|------|-------|
| `status` | TEXT | `'processing'`, `'review'`, `'completed'`, `'failed'`, `'cancelled'` |
| `vessel_id` | UUID | Created/linked vessel |
| `file_count`, `vehicle_count` | INT | Stats |

### `import_files`
Individual files within a batch.

### `audit_events`
Generic audit log for future admin features.

| Column | Type | Notes |
|--------|------|-------|
| `action` | TEXT | e.g. `'vehicle.mark_done'`, `'member.create'` |
| `entity_type`, `entity_id` | TEXT | Polymorphic reference |
| `metadata` | JSONB | Extra context |

### `member_devices`
Push notification tokens (future).

| Column | Type | Notes |
|--------|------|-------|
| `platform` | TEXT | `'android'`, `'ios'`, `'web'` |
| `token` | TEXT | FCM/APNs token |
| `last_seen_at` | TIMESTAMPTZ | |

---

## 6. Views

### `vessel_progress`
Aggregates per-vessel stats for boss dashboard:
- `total_recente`, `found_recente`, `done_recente`
- `urgent_pending`
- Includes `expected_old_vehicles`, `found_old_vehicles`

### `daily_inspection_stats`
Daily inspection counts by company, split by type.

---

## 7. RPC Functions

| Function | Purpose | Called from |
|----------|---------|-------------|
| `create_company_with_boss(name, boss_name, pin)` | Creates company + boss member + group chat | `CreateCompanyPage` |
| `verify_member_pin(member_id, pin)` | Returns boolean | `PinEntryPage` |
| `set_member_pin(member_id, pin)` | Updates PIN hash | Settings |
| `create_member(company_id, name, role, pin, avatar_idx)` | Adds team member | Team page |
| `generate_join_code()` | 6-char uppercase code | Internal |
| `get_or_create_direct_channel(company_id, member_a, member_b)` | DM channel | Chat |
| `match_reserve_on_import(company_id, vins[])` | Auto-match Réserve → Trouvé | Import confirm |
| `mark_messages_read(channel_id, member_id)` | Append to read_by array | ChatScreen |
| `get_unread_count(company_id, member_id)` | Total unread messages | Nav badge |

All SECURITY DEFINER functions run with elevated privileges — tighten grants in production.

---

## 8. Storage

**Bucket:** `inspection-photos` (public read)

**Policies:**
- `public_read_photos` — anyone can read
- `auth_upload_photos` — authenticated can insert
- `auth_delete_photos` — authenticated can delete

**Path convention:** `{companyId}/{inspectionId}/{photoKey}.jpg`

---

## 9. Realtime Publications

Tables added to `supabase_realtime`:
- `vehicles`, `inspections`, `reserve_inspections`, `vessels`, `members`
- `chat_messages`, `chat_channels`

Flutter uses `.stream(primaryKey: [...])` on these tables via repository implementations.

---

## 10. Flutter ↔ DB Mapping

| Flutter model | DB table(s) | State mapping |
|---------------|-------------|---------------|
| `Vehicle.status` | `vehicles.state` | pending→enAttente, found→trouve, done→fait |
| `Vessel.status` | `vessels.status` | active→actif, completed→terminé, archived→archivé |
| `ReserveItem.status` | `reserve_inspections.state` | captured/matched/done |
| `Member.role` | `members.role` | boss/employee → UserRole |
| `Inspection` | `inspections` | Joined with members, vessels for display |
| `ChatChannel`, `ChatMessage` | `chat_channels`, `chat_messages` | type group/direct |

**Primary keys for Realtime streams:**
- `vehicles`: `['vin', 'company_id']`
- Most others: `['id']`

---

## 11. RLS Policy Notes

Current development policies grant full access to `authenticated` role on all public tables. **Before production:**

1. Scope policies to `company_id` matching session claims or a custom JWT claim
2. Restrict boss-only operations (mark done, import, team management)
3. Restrict `members.pin_hash` from SELECT
4. Add service-role-only policies for admin functions

---

## 12. Common Queries for Agents

```sql
-- Active vessels with progress
SELECT * FROM vessel_progress WHERE company_id = '...' AND status = 'active';

-- Pending urgent vehicles
SELECT * FROM vehicles
WHERE company_id = '...' AND state = 'pending' AND urgent = true
ORDER BY created_at;

-- Unmatched reserve entries
SELECT * FROM reserve_inspections
WHERE company_id = '...' AND state = 'captured';

-- Today's inspections
SELECT * FROM inspections
WHERE company_id = '...' AND created_at >= CURRENT_DATE;
```

---

## 13. Idempotent Re-run

`db_run_query.sql` is designed to be re-runnable:
- `CREATE TABLE IF NOT EXISTS`
- `CREATE OR REPLACE` for functions and views
- `DROP TRIGGER IF EXISTS` before recreate
- Policy cleanup loop before recreate
- `ON CONFLICT DO NOTHING` for storage bucket and realtime tables

---

*Last updated: 2026-06-29 — schema version matches `db_run_query.sql`*
