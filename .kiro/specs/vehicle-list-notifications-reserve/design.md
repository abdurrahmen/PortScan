# Design Document — vehicle-list-notifications-reserve

## Overview

This document covers the technical design for six cohesive improvements to the PortScan Flutter/Dart application backed by Supabase:

1. **Vehicle Card Layout** — a new reusable `VehicleListTile` widget with a three-section row layout applied to SearchPage, MyReservePage, and LaReservePage.
2. **VIN OCR** — improved Gemini prompt for physical chassis plates, per-token matching, MIME detection, and better failure feedback.
3. **Notification System** — in-app bell/badge, a bottom-sheet notification list, Supabase Realtime streaming, and Firebase Cloud Messaging push notifications.
4. **DB Trigger for Reserve Matching** — a PostgreSQL AFTER INSERT trigger on `vehicles` that automatically transitions `reserve_inspections` from `captured` → `matched`.
5. **VIN Highlighting** — optional `query` parameter on `PsVinChip` for consistent search-query highlighting.
6. **Database Migration SQL** — a single additive, idempotent migration file at the project root.

All changes are additive. No existing tables, RPCs, or widgets are removed.

---

## Architecture

The feature spans four layers:

```
┌───────────────────────────────────────────────────────────────┐
│  Presentation Layer                                           │
│  SearchPage · MyReservePage · LaReservePage · VesselDetailPage│
│  PSAppBar (bell+badge) · NotificationSheet                    │
├───────────────────────────────────────────────────────────────┤
│  Widget / Core Layer                                          │
│  VehicleListTile · PsVinChip (+ query) · HighlightedText      │
│  NotificationSheet · AppNotificationTile                      │
├───────────────────────────────────────────────────────────────┤
│  Service / Repository Layer                                   │
│  NotificationRepository  ·  NotificationService (FCM)        │
│  GeminiService (updated) · ImportNotifier (updated)           │
│  VehicleRepository (updated) · MemberRepository (updated)     │
│  InspectionRepository (updated)                               │
├───────────────────────────────────────────────────────────────┤
│  Database Layer (Supabase PostgreSQL)                         │
│  notifications · member_devices tables                        │
│  trg_vehicle_insert_match_reserve trigger                     │
│  vehicles.transiteur column (ADD COLUMN IF NOT EXISTS)        │
└───────────────────────────────────────────────────────────────┘
```

### Key Architectural Decisions

- **Notification creation in Flutter, not DB triggers** — creates notifications synchronously after each relevant action using `NotificationRepository.createNotification(...)`, giving Flutter full control over titles, bodies, and routing data without complex PL/pgSQL string formatting.
- **FCM graceful degradation** — `NotificationService` wraps all Firebase calls in `kIsWeb` guards and try/catch blocks so the app runs on web/desktop without crashing.
- **Realtime for badge** — `unreadNotificationCountProvider` uses Supabase Realtime via `supabase.from('notifications').stream(...)`, so the bell badge updates live without polling.
- **Reserve matching dual approach** — the DB trigger handles new vehicle inserts automatically; the existing `match_reserve_on_import` RPC call is preserved as a belt-and-suspenders for cases where the trigger may not fire (e.g. bulk upserts).

---

## Components and Interfaces

### Feature 1 — VehicleListTile

**File:** `lib/core/widgets/vehicle_list_tile.dart`

```dart
class VehicleListTile extends StatelessWidget {
  const VehicleListTile({
    super.key,
    required this.v,
    required this.query,
    required this.categories,
    this.onTap,
    this.onInfoTap,
  });

  final Vehicle v;
  final String query;
  final List<VehicleCategory> categories;
  final VoidCallback? onTap;
  final VoidCallback? onInfoTap;
}
```

Layout (inner `Row`):

| Slot | Widget | Details |
|------|--------|---------|
| Left (`Expanded`) | `Column` | Top: `PsVinChip(vin: v.vin, query: query, onInfoTap: onInfoTap)` · Bottom: transiteur `Text(style: body12, color: textMuted)` or `SizedBox.shrink()` |
| Middle (`Expanded`) | `Column` | Top: `HighlightedText(text: v.model, query: query, style: body14)` · Bottom: category `PSChip` or `SizedBox.shrink()` |
| Right (fixed `SizedBox(width: 32)`) | `Column` | Top: urgent icon slot (16×16) — `Icon(LucideIcons.flame, color: error, size: 16)` if `v.urgent && v.status == enAttente`, else `SizedBox(16,16)` · Bottom: state icon (16×16) |

State icon mapping:

| Status | Icon | Color |
|--------|------|-------|
| `fait` | `LucideIcons.checkCheck` | `AppColors.primary` |
| `trouve` | `LucideIcons.checkCircle2` | `AppColors.success` |
| `enAttente` | `LucideIcons.clock` | `AppColors.warning` |
| `capture` | `LucideIcons.archive` | `AppColors.textSecondary` |

The widget is wrapped in `InkWell` that calls `onTap`.

**Call sites to update:**
- `SearchPage` — replace the `ListTile` body in `ListView.builder` with `VehicleListTile`
- `_EmployeeReserveCard` in `my_reserve_page.dart` — replace the top `Row` with `VehicleListTile`; keep the matched-banner `Column` below
- `_ReserveCard` in `la_reserve_page.dart` — replace the header portion with `VehicleListTile`; keep the linked-vessel chip below
- `VesselDetailPage` — optionally apply for visual consistency (not a hard requirement per spec but the design permits it)

### Feature 2 — VIN OCR Updates

**`lib/core/services/gemini_service.dart`** — `extractVinFromImage` changes:
- Prompt updated to explicitly mention physical chassis plates, embossed/stamped characters, and VIN character rules (O→0, I→1, Q→0).
- `maxOutputTokens` changed from `32` → `64`.

**`lib/presentation/employee/new_inspection_page.dart`** — changes:
- Add `String _mimeFromExtension(String path)` helper that returns `'image/jpeg'` for `.jpg`/`.jpeg`, `'image/png'` for `.png`, `'image/webp'` for `.webp`, defaulting to `'image/jpeg'`.
- Rewrite `_extractVinFromText(String text) → String?`:
  1. Split `text` on whitespace → `tokens`.
  2. For each token: test strict regex `[A-HJ-NPR-Z0-9]{17}` → return immediately on first match.
  3. Second pass: test relaxed `[A-Z0-9]{17}` → apply O→0, I→1, Q→0 and return.
  4. If no match: return `null` and let the caller show the toast with `text.substring(0, min(50, text.length))`.
- Update `_scanVin` to use `_mimeFromExtension(file.path)` instead of hardcoded `'image/jpeg'`.
- Update failure toast to include the first 50 chars of the raw Gemini response.

### Feature 3 — Notification System

#### New model: `AppNotification` in `lib/data/models.dart`

```dart
class AppNotification {
  final String id;
  final String companyId;
  final String? recipientMemberId;
  final String? senderMemberId;
  final String type; // new_vehicles | urgent_flag | reserve_matched | vehicle_done | inspection_submitted | member_joined
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final bool read;
  final DateTime createdAt;
}
```

#### `lib/data/repositories/notification_repository.dart`

```dart
abstract class NotificationRepository {
  Stream<int> watchUnreadCount();
  Stream<List<AppNotification>> watchNotifications();
  Future<void> markRead(String id);
  Future<void> markAllRead();
  Future<void> createNotification({
    required String companyId,
    String? recipientMemberId,
    String? senderMemberId,
    required String type,
    required String title,
    required String body,
    Map<String, dynamic> data,
  });
  Future<void> upsertDeviceToken({
    required String memberId,
    required String companyId,
    required String fcmToken,
    required String platform,
  });
}
```

Providers:
```dart
final notificationRepositoryProvider = Provider<NotificationRepository?>(...);
final unreadNotificationCountProvider = StreamProvider<int>(...);
final notificationsStreamProvider    = StreamProvider<List<AppNotification>>(...);
```

`watchUnreadCount` implementation uses `supabase.from('notifications').stream(primaryKey: ['id'])` filtered by `company_id` and maps to count where `read == false && (recipient_member_id == currentMemberId || recipient_member_id == null)`.

`watchNotifications` uses the same stream, filtered and sorted by `created_at DESC`, limited to 50.

#### `lib/core/services/notification_service.dart`

```dart
class NotificationService {
  /// Called from main() after Supabase init.
  static Future<void> init(WidgetRef ref) async { ... }
}
```

Responsibilities:
1. Guard `if (kIsWeb) return;` at the top of `init`.
2. Call `FirebaseMessaging.instance.requestPermission()`.
3. Await `FirebaseMessaging.instance.getToken()`.
4. Call `notificationRepo.upsertDeviceToken(...)`.
5. Register `FirebaseMessaging.onBackgroundMessage` handler.

#### `lib/core/widgets/ps_app_bar.dart` — PSAppBar update

Add optional `int? unreadCount` parameter. When the provider is needed, the widget watches `unreadNotificationCountProvider` internally via `ConsumerWidget`. The bell icon in `actions` becomes:

```dart
Stack(
  children: [
    IconButton(icon: Icon(LucideIcons.bell), onPressed: _openNotificationSheet),
    if (count > 0)
      Positioned(
        right: 6, top: 6,
        child: _BadgeCircle(count: count),
      ),
  ],
)
```

`_BadgeCircle` renders a 16×16 red circle with white text (capped at "99+").

#### `lib/core/widgets/notification_sheet.dart`

```dart
class NotificationSheet extends ConsumerWidget {
  static Future<void> show(BuildContext context) async {
    showModalBottomSheet(...);
  }
}

class AppNotificationTile extends StatelessWidget {
  final AppNotification notification;
}
```

`NotificationSheet.show` calls `notificationRepo.markAllRead()` on open. Groups items into "Aujourd'hui" and "Plus tôt" sections using `DateTime.now().day`.

#### Notification creation call sites

| Event | Where called | Type | Recipient |
|-------|-------------|------|-----------|
| Import vehicles | `ImportNotifier.importSelected()` after successful insert loop | `new_vehicles` | Employees whose `categoryIds` intersect imported `category_id` values |
| Flag urgent | `VehicleRepository.updateVehicle(urgent: true)` | `urgent_flag` | `null` (broadcast) |
| Reserve matched | `NewInspectionPage._submit()` after `addReserveItem` — triggered when `match_reserve_on_import` RPC returns a match | `reserve_matched` | `session.memberId` |
| Vehicle done | `VehicleRepository.updateVehicleStatus(done)` | `vehicle_done` | `vehicle.foundByMemberId` |
| Inspection submitted | `InspectionRepository.addInspection()` | `inspection_submitted` | Boss member id (fetched from members list) |
| Member joined | `MemberRepository.addMember()` | `member_joined` | Boss member id |

### Feature 4 — DB Trigger for Reserve Matching

The trigger lives entirely in SQL (migration file). No new Flutter code — the existing `reserveItemsStreamProvider` already listens to `reserve_inspections` via Realtime, so UI updates happen automatically when the trigger updates a row.

The existing `match_reserve_on_import` RPC call in `ImportNotifier.importSelected()` is kept as-is. The trigger and the RPC both guard with `state = 'captured'`, so running both is safe (idempotent: the second operation finds no matching `captured` rows).

### Feature 5 — VIN Highlighting (PsVinChip)

**`lib/core/widgets/ps_vin_chip.dart`** — updated signature:

```dart
class PsVinChip extends StatelessWidget {
  const PsVinChip({
    super.key,
    required this.vin,
    this.query = '',
    this.onInfoTap,
  });

  final String vin;
  final String query;    // NEW — defaults to ''
  final VoidCallback? onInfoTap;
}
```

Internal rendering logic:
- Compute `suffix = vin.length >= 6 ? vin.substring(vin.length - 6) : vin`.
- `prefix = vin.length > 6 ? '···' : ''`.
- When `query.isEmpty`: render as before (plain `RichText`).
- When `query.isNotEmpty`: replace the suffix `TextSpan` with `HighlightedText(text: suffix, query: query, style: monoStyle)`.

The `···` prefix is always rendered as a muted `TextSpan` — it is never part of the highlighted portion.

### Feature 6 — pubspec.yaml additions

No Firebase packages currently exist. The following packages must be added:

```yaml
# Firebase
firebase_core: ^3.6.0
firebase_messaging: ^15.1.3
```

These are the latest stable versions as of mid-2025. `firebase_core` is required as a peer dependency of `firebase_messaging`.

**Platform setup** (outside pubspec.yaml — documented for implementer):
- Android: `google-services.json` in `android/app/`
- iOS: `GoogleService-Info.plist` in `ios/Runner/`
- Web: Firebase JS SDK config in `web/index.html`
- `main.dart`: add `await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)` before `Supabase.initialize`, guarded by `if (!kIsWeb)` or using a proper options file.

---

## Data Models

### `notifications` table

| Column | Type | Constraints |
|--------|------|-------------|
| `id` | UUID | PK, DEFAULT gen_random_uuid() |
| `company_id` | UUID | NOT NULL, FK → companies(id) ON DELETE CASCADE |
| `recipient_member_id` | UUID | NULLABLE, FK → members(id) ON DELETE CASCADE |
| `sender_member_id` | UUID | NULLABLE, FK → members(id) ON DELETE SET NULL |
| `type` | TEXT | NOT NULL, CHECK IN ('new_vehicles','urgent_flag','reserve_matched','vehicle_done','inspection_submitted','member_joined') |
| `title` | TEXT | NOT NULL |
| `body` | TEXT | NOT NULL |
| `data` | JSONB | NOT NULL DEFAULT '{}' |
| `read` | BOOLEAN | NOT NULL DEFAULT false |
| `created_at` | TIMESTAMPTZ | NOT NULL DEFAULT now() |

### `member_devices` table

| Column | Type | Constraints |
|--------|------|-------------|
| `id` | UUID | PK, DEFAULT gen_random_uuid() |
| `member_id` | UUID | NOT NULL, FK → members(id) ON DELETE CASCADE |
| `company_id` | UUID | NOT NULL, FK → companies(id) ON DELETE CASCADE |
| `fcm_token` | TEXT | NOT NULL |
| `platform` | TEXT | NOT NULL (e.g. 'android', 'ios', 'web') |
| `updated_at` | TIMESTAMPTZ | NOT NULL DEFAULT now() |
| UNIQUE | | `(member_id, fcm_token)` |

### `AppNotification` Dart class (addition to `lib/data/models.dart`)

```dart
class AppNotification {
  final String id;
  final String companyId;
  final String? recipientMemberId;
  final String? senderMemberId;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final bool read;
  final DateTime createdAt;

  AppNotification({ ... });

  factory AppNotification.fromRow(Map<String, dynamic> row) { ... }
}
```

### `vehicles.transiteur` column

Already present in the Dart `Vehicle` model and `SupabaseVehicleRepository._mapRow`. The migration adds `ALTER TABLE public.vehicles ADD COLUMN IF NOT EXISTS transiteur TEXT` to ensure it is persisted in the DB.

---

## Correctness Properties

*A property is a characteristic or behavior that should hold true across all valid executions of a system — essentially, a formal statement about what the system should do. Properties serve as the bridge between human-readable specifications and machine-verifiable correctness guarantees.*

#### Property Analysis

Before listing properties, redundancy is eliminated:

- **1.3 (urgent icon) + 1.4-1.6 (state icon)** — both test icon selection logic in `VehicleListTile`. They can be combined into one comprehensive rendering property.
- **2.4-2.6 (VIN token extraction)** — strict match, relaxed match, and O/I/Q substitution all test the same `_extractVinFromText` function. Combined into one property covering all inputs.
- **3.3 (watchUnreadCount) + 3.4 (watchNotifications ordering/limit)** — different invariants on different functions; kept separate.
- **5.2 (highlight when query matches) + 5.3 (no highlight when empty) + 5.8 ('···' prefix preserved)** — all test `PsVinChip` rendering properties; kept separate as they verify distinct invariants.
- **4.3 (most recent reserve matched) + 4.4 (idempotent, only captures updated)** — test different invariants of the same trigger; kept separate.

---

### Property 1: VehicleListTile renders correct icons for all Vehicle states

*For any* `Vehicle` with any combination of `urgent` (bool) and `status` (`VehicleStatus`), rendering `VehicleListTile` should display the flame icon in the urgent slot if and only if `urgent == true && status == enAttente`, and should display the correct state icon (`checkCheck` for `fait`, `checkCircle2` for `trouve`, `clock` for `enAttente`) in the state slot.

**Validates: Requirements 1.3, 1.4, 1.5, 1.6**

---

### Property 2: VIN token extraction finds VIN in any string

*For any* string that contains exactly one valid 17-character VIN token (characters matching `[A-HJ-NPR-Z0-9]{17}`) separated from surrounding text by whitespace, `_extractVinFromText` should return that VIN. For any string with no such token (including strings with O/I/Q-containing tokens that after substitution form a valid VIN), it should apply substitution and return the corrected VIN or null.

**Validates: Requirements 2.4, 2.5, 2.6**

---

### Property 3: MIME type detection is correct for all known extensions

*For any* file path string with extension `.jpg`, `.jpeg`, `.png`, or `.webp`, `_mimeFromExtension(path)` should return the correct MIME type string. For any extension outside this set, it should return a safe default.

**Validates: Requirements 2.3**

---

### Property 4: watchUnreadCount emits correct unread count

*For any* set of N notification rows inserted for a member where K have `read = false` and (N-K) have `read = true`, `watchUnreadCount()` should emit K. The count should update immediately when a row's `read` field changes.

**Validates: Requirements 3.3**

---

### Property 5: watchNotifications returns ordered, bounded list

*For any* set of M notification rows for a member (M ≥ 0), `watchNotifications()` should emit a list of `min(M, 50)` items ordered by `created_at` descending (newest first).

**Validates: Requirements 3.4**

---

### Property 6: markRead is a precise single-row mutation

*For any* notification `id` that exists in the database, calling `markRead(id)` should result in exactly that row having `read = true`, while all other rows in the table remain unchanged.

**Validates: Requirements 3.5**

---

### Property 7: markAllRead makes all member notifications read

*For any* set of K unread notifications belonging to the current member (including broadcast `recipient_member_id IS NULL` rows for the same company), after `markAllRead()` completes, all K rows should have `read = true`.

**Validates: Requirements 3.6**

---

### Property 8: Bell badge visibility matches unread count

*For any* non-negative integer `n`, `PSAppBar` rendered with `unreadCount = n` should display a visible numeric badge showing `n` when `n > 0`, and no badge when `n == 0`.

**Validates: Requirements 3.7**

---

### Property 9: NotificationSheet groups notifications by date correctly

*For any* list of `AppNotification` objects where some have `createdAt` on today's date and some have `createdAt` on earlier dates, rendering `NotificationSheet` should place all today's notifications under the "Aujourd'hui" section header and all older notifications under the "Plus tôt" section header, with no notification appearing in the wrong section.

**Validates: Requirements 3.9**

---

### Property 10: Notification creation persists correct fields

*For any* valid notification parameters (type, title, body, recipient, data), calling `createNotification(...)` should result in exactly one new row in the `notifications` table whose `type`, `title`, `body`, `recipient_member_id`, and `data` fields match the provided values.

**Validates: Requirements 3.12, 3.13, 3.14, 3.15, 3.16, 3.17**

---

### Property 11: DB trigger matches reserve on vehicle insert

*For any* `(vin, company_id)` pair where a `reserve_inspections` row exists with `state = 'captured'` and the same `vin` and `company_id`, inserting a `vehicles` row with that `(vin, company_id)` should cause exactly one `reserve_inspections` row to transition to `state = 'matched'` with `matched_to_vin = vin`.

**Validates: Requirements 4.1, 4.2**

---

### Property 12: DB trigger updates only the most recent captured reserve

*For any* `(vin, company_id)` pair with K ≥ 2 `reserve_inspections` rows all in `state = 'captured'`, after a vehicle insert exactly 1 row should be `matched` (the one with the latest `created_at`) and K-1 rows should remain `captured`.

**Validates: Requirements 4.3**

---

### Property 13: DB trigger is idempotent for non-captured rows

*For any* `reserve_inspections` row in `state ∈ {matched, done}`, inserting a `vehicles` row with the same `vin` and `company_id` should leave that reserve row's `state` unchanged.

**Validates: Requirements 4.4**

---

### Property 14: PsVinChip highlights matching query in suffix

*For any* VIN string and any non-empty query string that appears as a substring in the last-6-character suffix of the VIN, rendering `PsVinChip(vin: vin, query: query)` should produce a widget tree containing `HighlightedText` with the matching characters highlighted.

**Validates: Requirements 5.2**

---

### Property 15: PsVinChip with empty query renders identically to baseline

*For any* VIN string, `PsVinChip(vin: vin, query: '')` should render the same text content (same characters, same prefix, no highlight spans) as the pre-feature `PsVinChip(vin: vin)` baseline.

**Validates: Requirements 5.3**

---

### Property 16: PsVinChip always shows '···' prefix for VINs longer than 6 chars

*For any* VIN string of length > 6 and any query string (including non-empty), rendering `PsVinChip` should always display the `···` prefix before the suffix, regardless of whether the query matches.

**Validates: Requirements 5.8**

---

## Error Handling

### VIN OCR (`new_inspection_page.dart`)
- Camera pick failure → catch in `_scanVin`, show `PSToastType.error` toast.
- Gemini API error → catch `GeminiException`, show `PSToastType.error` with `e.message`.
- No VIN found → show `PSToastType.info` toast with raw Gemini text prefix (first 50 chars).
- MIME type unknown → `_mimeFromExtension` returns `'image/jpeg'` as safe default.

### Notification Repository
- Supabase `PostgrestException` → wrapped in `AppException` (same pattern as all other repositories).
- Stream errors → providers surface `.error` state; UI falls back to showing no badge / empty sheet.
- `markRead`/`markAllRead` errors → silently logged in debug mode; UI can ignore (non-critical).

### NotificationService (FCM)
- `kIsWeb` → skip entire init block silently.
- `FirebaseException` → catch and log; token registration failure is non-fatal (push is optional).
- `getToken()` returns null → skip `upsertDeviceToken` call.
- Background message handler failure → log only; must not throw unhandled.

### DB Trigger
- If no matching `reserve_inspections` row exists → trigger function exits cleanly with no UPDATE.
- Multiple matches → LIMIT 1 / ORDER BY created_at DESC ensures only one row is updated.
- Trigger failure (e.g. constraint violation) → PostgreSQL rolls back the trigger's UPDATE but not the original vehicle INSERT (trigger uses its own savepoint context in PL/pgSQL).

### General
- All repositories follow the existing `try { ... } on PostgrestException catch (e) { throw AppException(...) } catch (e) { throw AppException('Erreur de connexion...') }` pattern.
- All providers return `null` when `companyId` is absent (pre-auth state), matching the existing pattern.

---

## Testing Strategy

### Dual Testing Approach

Both unit/widget tests and property-based tests are used:
- **Property tests** verify universal behaviors across many generated inputs (Properties 1-16 above).
- **Unit/widget tests** verify specific examples, page integration, and side-effect behaviors.

#### Property-Based Testing

The project targets Flutter/Dart. The recommended PBT library is **[`fast_check`](https://pub.dev/packages/fast_check)** (Dart port of fast-check) or **`glados`** (property-based testing for Dart). Both are available on pub.dev. If neither is available in the project, **`test`** package generators with randomized helpers suffice.

Each property test must run a **minimum of 100 iterations**.

Tag format for each property test:
```dart
// Feature: vehicle-list-notifications-reserve, Property N: <property_text>
```

**Properties to implement as PBT:**

| Property | Test Approach |
|----------|---------------|
| 1 | `VehicleListTile` widget test with generated `Vehicle` instances |
| 2 | Pure function test on `_extractVinFromText` with generated string inputs |
| 3 | Pure function test on `_mimeFromExtension` with generated path strings |
| 4 | Mock Supabase + generated notification row sets |
| 5 | Mock Supabase + generated notification row sets (M > 50) |
| 6 | Mock Supabase + generated notification ids |
| 7 | Mock Supabase + generated unread sets |
| 8 | Widget test with generated `int` values for `unreadCount` |
| 9 | Widget test with generated lists of `AppNotification` with varied `createdAt` dates |
| 10 | Mock NotificationRepository + generated parameter sets |
| 11 | DB integration test with generated `(vin, company_id)` pairs (or unit test with mock repository) |
| 12 | DB integration test with generated K ≥ 2 captured rows |
| 13 | DB integration test with generated non-captured states |
| 14 | Widget test with generated `(vin, query)` pairs where query ⊆ suffix |
| 15 | Widget test with generated VIN strings |
| 16 | Widget test with generated VIN strings of length > 6 |

### Unit/Widget Tests (Example-Based)

- `GeminiService.extractVinFromImage` request body contains required prompt substrings and `maxOutputTokens == 64` (Req 2.1, 2.2) — mock HTTP client.
- Tapping bell icon opens `NotificationSheet` (Req 3.8).
- Opening `NotificationSheet` calls `markAllRead()` (Req 3.10).
- Failure toast in `_scanVin` when Gemini returns error (Req 2.8).
- Failure toast includes first 50 chars of raw response when no VIN found (Req 2.7).
- `SearchPage`, `MyReservePage`, `LaReservePage` rows use `VehicleListTile` (Req 1.7, 1.8, 1.9).
- `PsVinChip` at each call site receives the correct `query` value (Req 5.4–5.7).

### Integration / Smoke Tests

- `notifications` and `member_devices` tables exist after migration (Req 6.1, 6.2).
- Indexes and RLS policies exist (Req 6.3–6.5).
- `trg_vehicle_insert_match_reserve` trigger exists in `pg_trigger` (Req 4.2, 6.7).
- Realtime publication includes `notifications` (Req 6.6).
- Migration SQL is idempotent: running it twice produces no errors (Req 4.7, 6.8).
- FCM token is stored in `member_devices` after `NotificationService.init()` on a real device (Req 3.11).

### Regression Coverage

- All existing `PsVinChip` call sites that do **not** pass `query` continue to compile and render correctly (Property 15 covers this).
- `match_reserve_on_import` RPC still executes without error when called from `importSelected` after the trigger is added (existing integration test / manual smoke test).
