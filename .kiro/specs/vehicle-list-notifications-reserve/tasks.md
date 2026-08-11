# Implementation Plan: vehicle-list-notifications-reserve

## Overview

Six cohesive improvements to the PortScan Flutter/Supabase app, implemented in dependency order:
(0) DB migration SQL file generated first so it can be run against Supabase before any Flutter code is tested;
(1) VehicleListTile widget + call-site updates;
(2) VIN OCR improvements in GeminiService and NewInspectionPage;
(3) Full notification system — model, repository, service, PSAppBar bell, NotificationSheet, and all call-site triggers;
(4) DB trigger for reserve matching (already captured in the migration file);
(5) PsVinChip VIN highlighting + call-site updates;
(6) Firebase packages in pubspec.yaml.

All changes are additive. Run `db_migration_notifications.sql` against Supabase **before** running the app.

---

## Tasks

- [ ] 1. Generate and verify the database migration SQL file
  - [ ] 1.1 Confirm `db_migration_notifications.sql` exists at project root with all required statements
    - Verify `ALTER TABLE public.vehicles ADD COLUMN IF NOT EXISTS transiteur TEXT`
    - Verify `CREATE TABLE IF NOT EXISTS public.notifications` with all columns and FK constraints from Req 3.1 / Req 6.1
    - Verify `CREATE TABLE IF NOT EXISTS public.member_devices` with UNIQUE `(member_id, fcm_token)` from Req 3.2 / Req 6.2
    - Verify performance indexes `idx_notifications_recipient`, `idx_notifications_created`, `idx_member_devices_member`, `idx_member_devices_token` — Req 6.3, 6.4
    - Verify `ALTER TABLE … ENABLE ROW LEVEL SECURITY` and `allow_authenticated` policies on both tables — Req 6.5
    - Verify `ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications` wrapped in idempotent `DO $$ BEGIN … EXCEPTION WHEN duplicate_object THEN NULL; END $$` — Req 6.6
    - Verify `CREATE OR REPLACE FUNCTION trg_vehicle_insert_match_reserve_fn` and `DROP TRIGGER IF EXISTS / CREATE TRIGGER trg_vehicle_insert_match_reserve` — Req 4.1, 4.2, 6.7
    - Verify no `DROP TABLE`, `TRUNCATE`, or `ALTER TABLE … DROP COLUMN` statements — Req 6.8
    - _Requirements: 4.1, 4.2, 6.1–6.9_

- [ ] 2. Add Firebase packages to pubspec.yaml
  - [ ] 2.1 Add `firebase_core: ^3.6.0` and `firebase_messaging: ^15.1.3` to `pubspec.yaml` dependencies
    - Add entries under the existing dependencies section
    - Run `flutter pub get` to resolve the new packages
    - _Requirements: 3.11_

- [ ] 3. Add `AppNotification` model to `lib/data/models.dart`
  - [ ] 3.1 Implement `AppNotification` class with `fromRow` factory in `lib/data/models.dart`
    - Fields: `id`, `companyId`, `recipientMemberId` (nullable), `senderMemberId` (nullable), `type`, `title`, `body`, `data` (Map), `read`, `createdAt`
    - `fromRow` maps DB snake_case columns to Dart camelCase fields; parse `createdAt` with `DateTime.parse`
    - _Requirements: 3.1_

- [ ] 4. Implement `NotificationRepository` in `lib/data/repositories/notification_repository.dart`
  - [ ] 4.1 Define abstract `NotificationRepository` interface and `SupabaseNotificationRepository` implementation
    - Abstract interface: `watchUnreadCount()`, `watchNotifications()`, `markRead(String id)`, `markAllRead()`, `createNotification({...})`, `upsertDeviceToken({...})`
    - Follow the same try/catch `PostgrestException` → `AppException` pattern as other repositories
    - _Requirements: 3.3, 3.4, 3.5, 3.6, 3.12–3.17_
  - [ ] 4.2 Implement `watchUnreadCount()` using `supabase.from('notifications').stream(primaryKey: ['id'])` filtered by `company_id`; map to `int` count where `read == false && (recipient_member_id == currentMemberId || recipient_member_id == null)`
    - _Requirements: 3.3_
  - [ ] 4.3 Implement `watchNotifications()` using the same stream, filter/sort by `created_at DESC`, limit 50
    - Map rows to `AppNotification.fromRow`
    - _Requirements: 3.4_
  - [ ] 4.4 Implement `markRead(String id)` — update `notifications.read = true` for that row
    - _Requirements: 3.5_
  - [ ] 4.5 Implement `markAllRead()` — update `read = true` for all unread rows belonging to current member in current company
    - _Requirements: 3.6_
  - [ ] 4.6 Implement `createNotification({required companyId, recipientMemberId, senderMemberId, required type, required title, required body, data})` — insert one row into `notifications`
    - _Requirements: 3.12–3.17_
  - [ ] 4.7 Implement `upsertDeviceToken({required memberId, required companyId, required fcmToken, required platform})` — upsert into `member_devices` on `(member_id, fcm_token)` conflict
    - _Requirements: 3.2_
  - [ ] 4.8 Add `notificationRepositoryProvider`, `unreadNotificationCountProvider`, and `notificationsStreamProvider` Riverpod providers at the bottom of the file
    - Return `null` / empty when `companyId` is absent (matches existing pattern in all other repositories)
    - _Requirements: 3.3, 3.4_
  - [ ]* 4.9 Write property test for `watchUnreadCount` — Property 4
    - **Property 4: watchUnreadCount emits correct unread count**
    - For any set of N rows where K have `read = false`, the stream emits K
    - Mock the Supabase stream with generated notification row sets
    - Run ≥ 100 iterations
    - **Validates: Requirements 3.3**
  - [ ]* 4.10 Write property test for `watchNotifications` ordering/limit — Property 5
    - **Property 5: watchNotifications returns ordered, bounded list**
    - For any M rows (M ≥ 0), stream emits `min(M, 50)` items ordered newest-first
    - Run ≥ 100 iterations
    - **Validates: Requirements 3.4**
  - [ ]* 4.11 Write property test for `markRead` — Property 6
    - **Property 6: markRead is a precise single-row mutation**
    - After `markRead(id)`, exactly that row has `read = true`; all other rows unchanged
    - Run ≥ 100 iterations
    - **Validates: Requirements 3.5**
  - [ ]* 4.12 Write property test for `markAllRead` — Property 7
    - **Property 7: markAllRead makes all member notifications read**
    - After `markAllRead()`, all K unread rows (including broadcast nulls) have `read = true`
    - Run ≥ 100 iterations
    - **Validates: Requirements 3.6**
  - [ ]* 4.13 Write property test for `createNotification` — Property 10
    - **Property 10: Notification creation persists correct fields**
    - For any valid params, exactly one new row matches all provided fields
    - Run ≥ 100 iterations
    - **Validates: Requirements 3.12, 3.13, 3.14, 3.15, 3.16, 3.17**

- [ ] 5. Checkpoint — Ensure all tests pass, ask the user if questions arise.

- [ ] 6. Implement `NotificationService` in `lib/core/services/notification_service.dart`
  - [ ] 6.1 Create `lib/core/services/notification_service.dart` with static `init(WidgetRef ref)` method
    - Guard `if (kIsWeb) return;` at top of `init`
    - Call `FirebaseMessaging.instance.requestPermission()`
    - Await `FirebaseMessaging.instance.getToken()` — skip upsert if null
    - Call `notificationRepo.upsertDeviceToken(memberId, companyId, fcmToken, platform)`
    - Register `FirebaseMessaging.onBackgroundMessage` handler (must be top-level function)
    - Wrap all Firebase calls in try/catch; log errors in debug mode; never rethrow
    - _Requirements: 3.11_

- [ ] 7. Update `main.dart` to initialize Firebase before Supabase
  - [ ] 7.1 Add `await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)` in `main()` guarded by `if (!kIsWeb)`, placed before `Supabase.initialize`
    - Import `firebase_core` and `firebase_options.dart` (to be created separately for each platform)
    - Document in a code comment that `google-services.json` (Android) and `GoogleService-Info.plist` (iOS) must be placed in their platform directories
    - _Requirements: 3.11_

- [ ] 8. Update `PSAppBar` with notification bell and badge
  - [ ] 8.1 Convert `PSAppBar` from `StatelessWidget` to `ConsumerWidget` in `lib/core/widgets/ps_app_bar.dart`
    - Watch `unreadNotificationCountProvider` internally
    - Add bell `IconButton` wrapping a `Stack` with a `_BadgeCircle` widget when count > 0
    - `_BadgeCircle`: 16×16 red circle, white text, count capped at "99+"
    - Bell `onPressed` calls `NotificationSheet.show(context)`
    - _Requirements: 3.7, 3.8_
  - [ ]* 8.2 Write property test for bell badge visibility — Property 8
    - **Property 8: Bell badge visibility matches unread count**
    - For any non-negative integer n: badge visible when n > 0, no badge when n == 0
    - Run ≥ 100 iterations using widget test with generated `int` values
    - **Validates: Requirements 3.7**

- [ ] 9. Implement `NotificationSheet` and `AppNotificationTile` in `lib/core/widgets/notification_sheet.dart`
  - [ ] 9.1 Create `lib/core/widgets/notification_sheet.dart` with `NotificationSheet` (`ConsumerWidget`) and `AppNotificationTile` (`StatelessWidget`)
    - `NotificationSheet.show(BuildContext)` opens `showModalBottomSheet`
    - On open, call `notificationRepo.markAllRead()` so badge clears immediately
    - Watch `notificationsStreamProvider` to build the list
    - Group items into "Aujourd'hui" (same calendar day) and "Plus tôt" sections
    - `AppNotificationTile` renders icon (by type), title, body, and relative time
    - _Requirements: 3.8, 3.9, 3.10_
  - [ ]* 9.2 Write property test for notification date grouping — Property 9
    - **Property 9: NotificationSheet groups notifications by date correctly**
    - For any list with today/older items, today's items appear under "Aujourd'hui" only
    - Run ≥ 100 iterations using widget test with generated `List<AppNotification>`
    - **Validates: Requirements 3.9**

- [ ] 10. Checkpoint — Ensure all tests pass, ask the user if questions arise.

- [ ] 11. Wire notification triggers into call sites
  - [ ] 11.1 Update `ImportNotifier.importSelected()` in `lib/features/import/notifiers/import_notifier.dart` to create `new_vehicles` notifications after successful insert loop
    - After `importedVins` list is built, call `notificationRepo.createNotification` for each employee whose `categoryIds` intersect the imported vehicles' category IDs
    - Title: vessel name + vehicle count summary; type: `new_vehicles`
    - _Requirements: 3.12_
  - [ ] 11.2 Update `SupabaseVehicleRepository.updateVehicle()` in `lib/data/repositories/vehicle_repository.dart` to create `urgent_flag` notification when `urgent == true`
    - Call `notificationRepo.createNotification` with `type: 'urgent_flag'`, `recipientMemberId: null` (broadcast), data containing VIN and model
    - _Requirements: 3.13_
  - [ ] 11.3 Update `SupabaseVehicleRepository.updateVehicleStatus()` to create `vehicle_done` notification when status transitions to `done`
    - Call `notificationRepo.createNotification` with `type: 'vehicle_done'`, `recipientMemberId: vehicle.foundByMemberId`, data containing VIN
    - _Requirements: 3.15_
  - [ ] 11.4 Update `SupabaseInspectionRepository.addInspection()` in `lib/data/repositories/inspection_repository.dart` to create `inspection_submitted` notification after successful insert
    - Fetch boss member ID from `members` table (role = 'boss', company_id matches)
    - Call `notificationRepo.createNotification` with `type: 'inspection_submitted'`, `recipientMemberId: bossId`, data containing member name and VIN
    - _Requirements: 3.16_
  - [ ] 11.5 Update `SupabaseMemberRepository.addMember()` in `lib/data/repositories/member_repository.dart` to create `member_joined` notification after member is created
    - Fetch boss member ID; call `notificationRepo.createNotification` with `type: 'member_joined'`, `recipientMemberId: bossId`, data containing new member's name
    - _Requirements: 3.17_
  - [ ] 11.6 Update `NewInspectionPage._submit()` in `lib/presentation/employee/new_inspection_page.dart` to create `reserve_matched` notification when `match_reserve_on_import` RPC returns a match
    - Call `notificationRepo.createNotification` with `type: 'reserve_matched'`, `recipientMemberId: session.memberId`, data containing matched VIN
    - _Requirements: 3.14_

- [ ] 12. Checkpoint — Ensure all tests pass, ask the user if questions arise.

- [ ] 13. Implement `VehicleListTile` widget
  - [ ] 13.1 Create `lib/core/widgets/vehicle_list_tile.dart` with the `VehicleListTile` widget
    - Constructor: `v` (Vehicle), `query` (String), `categories` (List<VehicleCategory>), `onTap` (VoidCallback?), `onInfoTap` (VoidCallback?)
    - Inner `Row` with three sections:
      - Left `Expanded`: `PsVinChip(vin: v.vin, query: query, onInfoTap: onInfoTap)` on top; transiteur `Text` (body12, textMuted) below, or `SizedBox.shrink()` if null
      - Middle `Expanded`: `HighlightedText(text: v.model, query: query, style: body14)` on top; category `PSChip` (matched by `v.categoryId`) below, or `SizedBox.shrink()`
      - Right `SizedBox(width: 32)`: urgent icon slot (16×16) — `Icon(LucideIcons.flame, color: AppColors.error, size: 16)` when `v.urgent && v.status == VehicleStatus.enAttente`, else `SizedBox(16, 16)`; state icon (16×16) below per status mapping
    - State icon mapping: `fait` → `checkCheck`/primary, `trouve` → `checkCircle2`/success, `enAttente` → `clock`/warning, `capture` → `archive`/textSecondary
    - Wrap in `InkWell` with `onTap`
    - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.10_
  - [ ]* 13.2 Write property test for `VehicleListTile` icon rendering — Property 1
    - **Property 1: VehicleListTile renders correct icons for all Vehicle states**
    - For any `Vehicle` with any combination of `urgent` (bool) and `status` (`VehicleStatus`), flame appears iff `urgent == true && status == enAttente`; state icon matches status
    - Widget test with generated `Vehicle` instances, run ≥ 100 iterations
    - **Validates: Requirements 1.3, 1.4, 1.5, 1.6**

- [ ] 14. Update `VehicleListTile` call sites
  - [ ] 14.1 Replace the `ListTile` body in `SearchPage`'s `ListView.builder` with `VehicleListTile`
    - Pass `v`, `query: _searchCtrl.text`, `categories`, `onTap`, `onInfoTap`
    - _Requirements: 1.7_
  - [ ] 14.2 Replace the top `Row` in `_EmployeeReserveCard` in `lib/presentation/employee/my_reserve_page.dart` with `VehicleListTile`
    - Preserve the "Correspondance trouvée !" matched-banner `Column` below the tile
    - Pass `query: _searchCtrl.text` (or empty string if no search on that page)
    - _Requirements: 1.8_
  - [ ] 14.3 Replace the header portion in `_ReserveCard` in `lib/presentation/boss/la_reserve_page.dart` with `VehicleListTile`
    - Preserve the linked-vessel chip `Row` below the tile
    - _Requirements: 1.9_

- [ ] 15. Checkpoint — Ensure all tests pass, ask the user if questions arise.

- [ ] 16. Update `PsVinChip` with optional `query` parameter
  - [ ] 16.1 Add `query` parameter (default `''`) to `PsVinChip` in `lib/core/widgets/ps_vin_chip.dart`
    - When `query.isEmpty`: render existing plain `RichText` unchanged
    - When `query.isNotEmpty`: replace the suffix `TextSpan` with `HighlightedText(text: suffix, query: query, style: monoStyle)` widget (use `WidgetSpan` or restructure to `Row`)
    - Always render `'···'` prefix as muted `TextSpan` for VINs longer than 6 chars — never highlight the prefix
    - _Requirements: 5.1, 5.2, 5.3, 5.8_
  - [ ]* 16.2 Write property test for `PsVinChip` highlighting — Property 14
    - **Property 14: PsVinChip highlights matching query in suffix**
    - For any `(vin, query)` where query ⊆ last-6-char suffix, widget tree contains highlighted characters
    - Run ≥ 100 iterations
    - **Validates: Requirements 5.2**
  - [ ]* 16.3 Write property test for `PsVinChip` with empty query — Property 15
    - **Property 15: PsVinChip with empty query renders identically to baseline**
    - `PsVinChip(vin: vin, query: '')` renders same text content as pre-feature baseline
    - Run ≥ 100 iterations with generated VIN strings
    - **Validates: Requirements 5.3**
  - [ ]* 16.4 Write property test for `PsVinChip` `···` prefix preservation — Property 16
    - **Property 16: PsVinChip always shows '···' prefix for VINs longer than 6 chars**
    - For any VIN of length > 6 and any query, `···` prefix always appears
    - Run ≥ 100 iterations
    - **Validates: Requirements 5.8**

- [ ] 17. Pass `query` parameter to `PsVinChip` at all remaining call sites
  - [ ] 17.1 Update `SearchPage` to pass `query: _searchCtrl.text` to all `PsVinChip` instances (including any inside `VehicleListTile` — already covered by 14.1 via `VehicleListTile.query`)
    - _Requirements: 5.4_
  - [ ] 17.2 Update `VesselDetailPage` (`lib/presentation/boss/vessel_detail_page.dart`) to pass `query: _searchCtrl.text` to every `PsVinChip` in both boss and read-only employee views
    - _Requirements: 5.5_
  - [ ] 17.3 Update `LaReservePage` to pass `query: _searchCtrl.text` to every `PsVinChip`
    - _Requirements: 5.6_
  - [ ] 17.4 Update `MyReservePage` to pass `query: _searchCtrl.text` to every `PsVinChip`
    - _Requirements: 5.7_

- [ ] 18. Implement VIN OCR improvements
  - [ ] 18.1 Update `GeminiService.extractVinFromImage()` prompt and token limit in `lib/core/services/gemini_service.dart`
    - Extend prompt to explicitly mention physical chassis plates, embossed/stamped/painted characters on metal, and that ambiguous chars (O vs 0, I vs 1, Q vs 0) must be resolved using standard VIN rules
    - Change `maxOutputTokens` from `32` to `64`
    - _Requirements: 2.1, 2.2_
  - [ ] 18.2 Add `_mimeFromExtension(String path)` helper and rewrite `_extractVinFromText(String text)` in `lib/presentation/employee/new_inspection_page.dart`
    - `_mimeFromExtension`: `.jpg`/`.jpeg` → `'image/jpeg'`; `.png` → `'image/png'`; `.webp` → `'image/webp'`; default `'image/jpeg'`
    - `_extractVinFromText`: split on whitespace → iterate tokens; strict pass `[A-HJ-NPR-Z0-9]{17}` → return immediately; relaxed pass `[A-Z0-9]{17}` → apply O→0, I→1, Q→0 substitution → return; no match → return null
    - Update `_scanVin` to use `_mimeFromExtension(file.path)` instead of hardcoded `'image/jpeg'`
    - Update failure toast to include first 50 chars of raw Gemini response (`text.substring(0, min(50, text.length))`)
    - _Requirements: 2.3, 2.4, 2.5, 2.6, 2.7, 2.8_
  - [ ]* 18.3 Write property test for `_mimeFromExtension` — Property 3
    - **Property 3: MIME type detection is correct for all known extensions**
    - For paths ending in `.jpg`, `.jpeg`, `.png`, `.webp` returns correct MIME; unknown extensions return `'image/jpeg'`
    - Run ≥ 100 iterations with generated path strings
    - **Validates: Requirements 2.3**
  - [ ]* 18.4 Write property test for `_extractVinFromText` — Property 2
    - **Property 2: VIN token extraction finds VIN in any string**
    - For any string containing one valid 17-char VIN token surrounded by whitespace, returns that VIN; for O/I/Q-containing tokens applies substitution
    - Run ≥ 100 iterations with generated string inputs
    - **Validates: Requirements 2.4, 2.5, 2.6**

- [ ] 19. Final checkpoint — Ensure all tests pass, ask the user if questions arise.

---

## Notes

- Tasks marked with `*` are optional and can be skipped for a faster MVP
- **Run `db_migration_notifications.sql` against Supabase before starting the app** — task 1 must be verified first
- The DB trigger (task 1) and the existing `match_reserve_on_import` RPC (untouched) are both idempotent; running both is safe
- Firebase platform config files (`google-services.json`, `GoogleService-Info.plist`, `Firebase.js` for web) must be obtained from the Firebase console and placed in their respective platform directories — this is outside the scope of Flutter code tasks
- `NotificationService.init()` is a no-op on web (`kIsWeb` guard) so web and desktop builds are unaffected
- All repositories follow the existing `try { … } on PostgrestException catch (e) { throw AppException(…) }` pattern
- Properties 11–13 (DB trigger idempotency and ordering) are best verified via integration test against the live Supabase instance after running the migration

## Task Dependency Graph

```json
{
  "waves": [
    { "id": 0, "tasks": ["1.1"] },
    { "id": 1, "tasks": ["2.1", "3.1"] },
    { "id": 2, "tasks": ["4.1", "4.2", "4.3", "4.4", "4.5", "4.6", "4.7", "4.8"] },
    { "id": 3, "tasks": ["4.9", "4.10", "4.11", "4.12", "4.13", "6.1", "13.1"] },
    { "id": 4, "tasks": ["7.1", "8.1", "9.1", "13.2", "16.1"] },
    { "id": 5, "tasks": ["8.2", "9.2", "16.2", "16.3", "16.4"] },
    { "id": 6, "tasks": ["11.1", "11.2", "11.3", "11.4", "11.5", "14.1", "14.2", "14.3", "17.1", "17.2", "17.3", "17.4"] },
    { "id": 7, "tasks": ["11.6", "18.1"] },
    { "id": 8, "tasks": ["18.2"] },
    { "id": 9, "tasks": ["18.3", "18.4"] }
  ]
}
```
