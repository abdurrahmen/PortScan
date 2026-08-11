# Requirements Document

## Introduction

This feature delivers five product improvements to the PortScan Flutter app, plus the database migrations required to support them. The improvements are: (1) a redesigned two-column vehicle card layout in the search and reserve pages, (2) an improved Gemini-based VIN OCR pipeline for physical chassis plates, (3) a full notification system with in-app bell/badge and Firebase Cloud Messaging push, (4) real-time automatic VIN matching between newly-imported vehicles and reserve items, and (5) VIN highlighting in search results consistent with the existing model-name highlighting.

All changes must remain additive — no existing tables, columns, RPCs, or Flutter widgets may be removed or broken.

---

## Glossary

- **VehicleCard**: A list tile or card widget that displays a single vehicle's data (VIN, model, transiteur, status icons) in `search_page.dart`, `my_reserve_page.dart`, and `la_reserve_page.dart`.
- **PsVinChip**: The existing widget in `lib/core/widgets/ps_vin_chip.dart` that renders the last 6 characters of a VIN in a monospace chip.
- **HighlightedText**: The existing widget in `lib/core/widgets/highlighted_text.dart` that renders text with case-insensitive highlight spans matching a query string.
- **PSAppBar**: The existing widget in `lib/core/widgets/ps_app_bar.dart` used as the top app bar throughout the app.
- **GeminiService**: The service in `lib/core/services/gemini_service.dart` that communicates with the Gemini API.
- **VIN_Scanner**: The VIN OCR subsystem in `new_inspection_page.dart` that calls `GeminiService.extractVinFromImage()` and extracts a valid VIN from the response.
- **NotificationRepository**: A new data-layer class responsible for CRUD and real-time streaming of `notifications` rows.
- **NotificationService**: A new service class responsible for Firebase Cloud Messaging setup, token registration, and background message handling.
- **NotificationSheet**: A new bottom-sheet widget that lists recent notifications grouped by date.
- **BellIcon**: The bell icon widget rendered inside `PSAppBar` (and shell-level app bars) that shows an unread badge count.
- **ReserveMatchTrigger**: The new PostgreSQL trigger `trg_vehicle_insert_match_reserve` that fires AFTER INSERT on `vehicles` and automatically transitions matching `reserve_inspections` rows from `captured` to `matched`.
- **reserve_inspections**: The existing Supabase table that stores employee reserve items; state values are `captured`, `matched`, `done`.
- **notifications**: A new Supabase table that stores in-app notification records per company.
- **member_devices**: A new Supabase table that stores FCM push tokens per member per device.
- **SearchPage**: The employee vehicle search screen at `lib/presentation/employee/search_page.dart`.
- **MyReservePage**: The employee reserve screen at `lib/presentation/employee/my_reserve_page.dart`.
- **LaReservePage**: The boss reserve screen at `lib/presentation/boss/la_reserve_page.dart`.
- **VesselDetailPage**: The vessel vehicle list screen at `lib/presentation/boss/vessel_detail_page.dart`.
- **Transiteur**: The shipping agent/transit company name stored in `vehicles.transiteur`.

---

## Requirements

---

### Requirement 1: Redesigned Vehicle Card Layout

**User Story:** As an employee or boss, I want vehicle list items to show the VIN, agent name, model, and status in a clear two-column grid so that I can scan the list faster without the current single-row crowding.

#### Acceptance Criteria

1. THE VehicleCard SHALL render a two-column grid layout where the left column displays the VIN (top) and the transiteur/agent name (bottom), and the right column displays the vehicle model name (top) and an optional category chip (bottom).

2. THE VehicleCard SHALL render status icons stacked vertically on the far right of the card, with the urgent icon (if applicable) above the state icon, so that the two icons are never side-by-side.

3. WHEN `v.urgent` is `true` AND `v.status` is `VehicleStatus.enAttente`, THE VehicleCard SHALL display a `LucideIcons.flame` or `LucideIcons.alertTriangle` icon in the urgent slot; otherwise THE VehicleCard SHALL leave the urgent slot empty so that the layout does not shift.

4. WHEN `v.status` is `VehicleStatus.fait`, THE VehicleCard SHALL display a `LucideIcons.checkCheck` icon (primary color) in the state slot.

5. WHEN `v.status` is `VehicleStatus.trouve`, THE VehicleCard SHALL display a `LucideIcons.checkCircle2` icon (success color) in the state slot.

6. WHEN `v.status` is `VehicleStatus.enAttente` AND the vehicle is not urgent, THE VehicleCard SHALL display a `LucideIcons.clock` icon (warning color) in the state slot.

7. THE SearchPage SHALL apply the new VehicleCard layout to every vehicle row in its `ListView.builder`.

8. THE MyReservePage SHALL apply the new VehicleCard layout to every `_EmployeeReserveCard`, replacing the previous flat row layout, while preserving the "Correspondance trouvée !" matched banner below the grid.

9. THE LaReservePage SHALL apply the new VehicleCard layout to every `_ReserveCard`, while preserving the linked-vessel chip below the grid.

10. WHEN no transiteur is available for a vehicle, THE VehicleCard SHALL leave the transiteur slot empty without collapsing the left column layout.

---

### Requirement 2: Improved VIN OCR via Gemini Camera Scan

**User Story:** As an employee, I want the VIN camera scan to correctly read chassis plates stamped or embossed on physical vehicles so that I don't have to type in VINs manually after a failed scan.

#### Acceptance Criteria

1. WHEN `GeminiService.extractVinFromImage()` is called, THE GeminiService SHALL send a prompt that explicitly instructs the model that it is reading a VIN or chassis number plate on a physical vehicle, that characters may be embossed, stamped, or painted on metal, and that ambiguous characters (O vs 0, I vs 1, Q vs 0) must be resolved using standard VIN rules.

2. THE GeminiService SHALL set `maxOutputTokens` to 64 for VIN-scan requests (increased from 32).

3. WHEN a file is picked from the camera, THE VIN_Scanner SHALL detect the MIME type from the file extension (`image/jpeg` for `.jpg`/`.jpeg`, `image/png` for `.png`, `image/webp` for `.webp`) instead of using the hardcoded value `'image/jpeg'`.

4. WHEN `_extractVinFromText()` processes the Gemini response, THE VIN_Scanner SHALL split the response on whitespace and evaluate each token independently rather than applying `firstMatch` on the full raw string, so that a VIN embedded mid-sentence is not missed.

5. WHEN a token passes strict VIN validation (17 chars, no I/O/Q), THE VIN_Scanner SHALL return that token immediately as the detected VIN.

6. WHEN no strict-match token is found but a relaxed 17-char token exists, THE VIN_Scanner SHALL apply per-token O→0, I→1, Q→0 substitution before returning the result.

7. WHEN no valid VIN is detected after scanning all tokens, THE VIN_Scanner SHALL show a failure toast that includes the first 50 characters of the raw Gemini response so that the employee can read any partial result manually.

8. IF the Gemini API returns an error during VIN scanning, THEN THE VIN_Scanner SHALL display the error message in a toast of type `PSToastType.error` and leave the VIN field unchanged.

---

### Requirement 3: In-App and Push Notification System

**User Story:** As an employee or boss, I want to receive in-app and push notifications for key events so that I stay informed without having to actively poll the app.

#### Acceptance Criteria

1. THE System SHALL store notification records in a `notifications` table with columns: `id` (UUID PK), `company_id` (UUID FK companies), `recipient_member_id` (UUID FK members, nullable for broadcast), `sender_member_id` (UUID FK members, nullable for system), `type` (TEXT, one of: `new_vehicles`, `urgent_flag`, `reserve_matched`, `vehicle_done`, `inspection_submitted`, `member_joined`), `title` (TEXT), `body` (TEXT), `data` (JSONB), `read` (BOOLEAN DEFAULT false), `created_at` (TIMESTAMPTZ DEFAULT now()).

2. THE System SHALL store FCM device tokens in a `member_devices` table with columns: `id` (UUID PK), `member_id` (UUID FK members), `company_id` (UUID FK companies), `fcm_token` (TEXT), `platform` (TEXT), `updated_at` (TIMESTAMPTZ DEFAULT now()).

3. THE NotificationRepository SHALL expose `watchUnreadCount()` returning a `Stream<int>` that emits the count of `notifications` rows where `recipient_member_id` equals the current member's id (or `recipient_member_id IS NULL` for the same company) AND `read = false`.

4. THE NotificationRepository SHALL expose `watchNotifications()` returning a `Stream<List<AppNotification>>` ordered by `created_at DESC`, limited to the 50 most recent notifications for the current member.

5. THE NotificationRepository SHALL expose `markRead(String id)` that updates `notifications.read = true` for the given row.

6. THE NotificationRepository SHALL expose `markAllRead()` that updates `read = true` for all unread notifications belonging to the current member in the current company.

7. THE PSAppBar (and any shell-level app bars) SHALL display a `BellIcon` action button that shows a numeric badge when `watchUnreadCount()` emits a value greater than 0, and shows no badge when the unread count is 0.

8. WHEN the user taps the `BellIcon`, THE System SHALL open the `NotificationSheet` bottom sheet.

9. THE NotificationSheet SHALL display notifications grouped into two sections: "Aujourd'hui" for notifications created on the current calendar day, and "Plus tôt" for older notifications.

10. WHEN the `NotificationSheet` is opened, THE NotificationRepository SHALL call `markAllRead()` so that all visible notifications are marked read and the badge clears.

11. THE NotificationService SHALL initialize Firebase Cloud Messaging on app startup, request notification permissions, and register the device FCM token into the `member_devices` table for the current member.

12. WHEN a boss imports new vehicles to a vessel, THE System SHALL create a `notifications` row of type `new_vehicles` for each employee whose `categoryIds` intersect with the imported vehicles' `category_id` values, with a title and body summarising the vessel name and vehicle count.

13. WHEN a boss flags a vehicle as urgent (`vehicles.urgent = true`), THE System SHALL create a `notifications` row of type `urgent_flag` with `recipient_member_id = NULL` (broadcast to all company members) containing the vehicle VIN and model in `data`.

14. WHEN a `reserve_inspections` row transitions from `captured` to `matched`, THE System SHALL create a `notifications` row of type `reserve_matched` addressed to the `member_id` of that reserve item, containing the matched VIN and vessel name in `data`.

15. WHEN a vehicle's state is updated to `done`, THE System SHALL create a `notifications` row of type `vehicle_done` addressed to the member identified by `found_by_member_id`, containing the VIN in `data`.

16. WHEN a new inspection is inserted, THE System SHALL create a `notifications` row of type `inspection_submitted` addressed to the boss member of the company, containing the submitting member's name and VIN in `data`.

17. WHEN a new member joins the company, THE System SHALL create a `notifications` row of type `member_joined` addressed to the boss member of the company, containing the new member's name in `data`.

18. THE `notifications` table SHALL have RLS enabled with an `allow_authenticated` policy (same pattern as existing tables) permitting all authenticated and anon roles full access.

19. THE `member_devices` table SHALL have RLS enabled with an `allow_authenticated` policy permitting all authenticated and anon roles full access.

20. THE `notifications` table SHALL be added to the `supabase_realtime` publication so that `NotificationRepository.watchUnreadCount()` and `watchNotifications()` receive live updates.

---

### Requirement 4: Real-Time Reserve VIN Matching via DB Trigger

**User Story:** As an employee, I want my reserve items to automatically update to "matched" the moment a boss imports a vehicle with the same VIN, without waiting for manual RPC calls, so that I see the match in real-time.

#### Acceptance Criteria

1. THE System SHALL create a PostgreSQL trigger function `trg_vehicle_insert_match_reserve_fn` that, for each newly inserted `vehicles` row, checks `reserve_inspections` for a row where `company_id` matches, `vin` matches (case-insensitive, normalised to uppercase), and `state = 'captured'`, and if found updates that row to `state = 'matched'`, `matched_to_vin = NEW.vin`, `matched_at = now()`.

2. THE System SHALL attach this trigger function as `trg_vehicle_insert_match_reserve` firing AFTER INSERT on `public.vehicles` FOR EACH ROW, using `CREATE OR REPLACE` semantics.

3. WHEN multiple `reserve_inspections` rows match the same VIN for the same company, THE ReserveMatchTrigger SHALL update only the most recently created one (by `created_at DESC LIMIT 1`) to avoid duplicate matches.

4. THE ReserveMatchTrigger SHALL be idempotent: it SHALL only update `reserve_inspections` rows whose current `state = 'captured'`, so that already-matched or done items are never re-processed.

5. WHEN a `reserve_inspections` row is updated to `state = 'matched'` by the trigger, THE Supabase Realtime subscription on `reserve_inspections` (already active) SHALL push the change to the employee's `reserveItemsStreamProvider`, causing the UI to update without any additional Flutter code.

6. WHEN a `reserve_inspections` row transitions from `captured` to `matched` and the Realtime update arrives, THE MyReservePage SHALL immediately display the "Correspondance trouvée !" banner on that card because the existing `_EmployeeReserveCard` already renders this banner when `item.status == 'matched'`.

7. THE ReserveMatchTrigger SQL SHALL be expressed using `CREATE OR REPLACE FUNCTION` and `DROP TRIGGER IF EXISTS` / `CREATE TRIGGER` so that running the migration multiple times is safe.

---

### Requirement 5: VIN Highlighting in Search Results

**User Story:** As an employee, I want matching characters in a VIN to be highlighted when I type in the search box, just like model names are already highlighted, so that I can spot the matching portion instantly.

#### Acceptance Criteria

1. THE PsVinChip SHALL accept an optional `query` parameter of type `String` (defaulting to empty string).

2. WHEN `query` is non-empty and the VIN contains characters matching the query, THE PsVinChip SHALL render the matching characters with a yellow highlight background using `HighlightedText` internally instead of plain `RichText`.

3. WHEN `query` is empty or the VIN does not contain matching characters, THE PsVinChip SHALL render the VIN exactly as before so that no regression occurs for call sites that do not pass `query`.

4. THE SearchPage SHALL pass `_searchCtrl.text` as the `query` parameter to every `PsVinChip` instance in its vehicle list so that VIN characters matching the search query are highlighted.

5. THE VesselDetailPage SHALL pass `_searchCtrl.text` as the `query` parameter to every `PsVinChip` instance in its vehicle list, for both the boss view and the read-only employee view.

6. THE LaReservePage SHALL pass `_searchCtrl.text` as the `query` parameter to every `PsVinChip` instance in its reserve list.

7. THE MyReservePage SHALL pass `_searchCtrl.text` as the `query` parameter to every `PsVinChip` instance in its reserve list.

8. WHEN `PsVinChip` renders the full VIN with highlighting, THE widget SHALL still display the `···` prefix for VINs longer than 6 characters, with highlighting only applied to the visible suffix portion.

---

### Requirement 6: Database Migrations (Additive SQL)

**User Story:** As a developer, I want all new database objects created with additive, idempotent SQL so that running the migration against a live database never drops or truncates existing data.

#### Acceptance Criteria

1. THE Migration SQL SHALL create the `notifications` table using `CREATE TABLE IF NOT EXISTS` with the schema defined in Requirement 3 AC1, including a foreign key from `company_id` to `companies`, a foreign key from `recipient_member_id` to `members` (ON DELETE CASCADE), and a foreign key from `sender_member_id` to `members` (ON DELETE SET NULL).

2. THE Migration SQL SHALL create the `member_devices` table using `CREATE TABLE IF NOT EXISTS` with the schema defined in Requirement 3 AC2, including a UNIQUE constraint on `(member_id, fcm_token)` to prevent duplicate token registrations.

3. THE Migration SQL SHALL create performance indexes: `idx_notifications_recipient` on `notifications(company_id, recipient_member_id, read)` and `idx_notifications_created` on `notifications(company_id, created_at DESC)`.

4. THE Migration SQL SHALL create performance indexes: `idx_member_devices_member` on `member_devices(member_id)` and `idx_member_devices_token` on `member_devices(fcm_token)`.

5. THE Migration SQL SHALL enable RLS on both new tables and create `allow_authenticated` policies matching the pattern used for all existing tables.

6. THE Migration SQL SHALL add the `notifications` table to the `supabase_realtime` publication using the existing idempotent `DO $$ BEGIN … EXCEPTION WHEN duplicate_object THEN NULL; END $$` pattern.

7. THE Migration SQL SHALL create the trigger function `trg_vehicle_insert_match_reserve_fn` using `CREATE OR REPLACE FUNCTION` and attach it as `trg_vehicle_insert_match_reserve` on `public.vehicles` AFTER INSERT using `DROP TRIGGER IF EXISTS` followed by `CREATE TRIGGER`.

8. THE Migration SQL SHALL NOT use `DROP TABLE`, `TRUNCATE`, `ALTER TABLE … DROP COLUMN`, or any other destructive statement that affects existing tables or columns.

9. THE Migration SQL SHALL include a `transiteur` column on `vehicles` as `ALTER TABLE public.vehicles ADD COLUMN IF NOT EXISTS transiteur TEXT` so that the Flutter `Vehicle` model's `transiteur` field is persisted in the database.
