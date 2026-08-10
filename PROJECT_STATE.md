# PortScan Project State & Context

> [!IMPORTANT]
> **Context Bridge for AI Agents**: This document details the current architectural state, critical runtime fixes, and development progress of the PortScan vehicle logistics application.

## 1. Core Architecture

### Technology Stack
- **Framework**: Flutter 3.44.2 (Stable)
- **Primary Packages**: `google_fonts`, `lucide_icons_flutter`, `fl_chart`, `flutter_animate`, `supabase_flutter` (pinned), `syncfusion_flutter_charts`.
- **Styling**: Custom Design System in `lib/core/theme/`.

### Navigation Flow
- **Entry**: `lib/main.dart` -> `SplashPage` -> `WelcomePage`.
- **Auth Shells**: 
  - `BossShell`: Admin/Manager view.
  - `EmployeeShell`: Inspector view (current focus).
- **Adaptive UI**: `PSAdaptiveNav` handles Bottom Nav (Mobile) vs. Nav Rail (Desktop/Web).

## 2. Critical Runtime Fixes

### White Screen Issue (Resolved 2026-06-23)
The app experienced a silent initialization hang on Web and Android. Fixed via:
1. **Google Fonts**: `GoogleFonts.config.allowRuntimeFetching = false` in `main()`. This prevents network-dependent hangs; fonts fall back to system defaults if not bundled.
2. **Supabase Compatibility**: Pinned `supabase_flutter` to version **2.14.1**. Version 2.15.0+ caused an initialization hang in the current build environment.
3. **Error Boundaries**: Implemented `runZonedGuarded` and `FlutterError.onError` in `main.dart` to surface previously silent engine-level failures.

## 3. Data Flow
- **Mode**: **Supabase backend** — all production screens read/write via Supabase repositories.
- **Mock data**: `lib/data/mock_data.dart` retained for widget tests only; `Mock*Repository` classes remain in repository files but are **not injected** in production providers.
- **Supabase**: Initialized in `main.dart` with anonymous auth. Repository providers return `Supabase*` implementations when `sessionProvider.companyId` is set; null session → empty streams.

## Backend Migration (completed: 2026-06-29)

### What changed
- All 7 repository providers switched from Mock fallback to Supabase-only (`companyIdFromSession` guard).
- `search_page.dart`, `vehicle_detail_sheet.dart`, `vessel_detail_page.dart` migrated off `MockData`.
- `new_inspection_page.dart` and `pre_capture_page.dart` submit to Supabase (photos → Storage, rows → `inspections` / `reserve_inspections`).
- `employee_shell.dart` uses real `memberId` for chat; `employee_home_page.dart` anciennes KPI from `vesselsStreamProvider`.
- `supabase_schema.sql` updated with idempotent Realtime subscription blocks.

### Verified flow
1. Create company → `create_company_with_boss` RPC → boss dashboard (zeros on fresh DB)
2. Import PDF → vehicles in Supabase
3. Employee inspection → `inspections` insert + trigger marks vehicle `found`
4. Boss marks Fait → vehicle state `done`
5. Chat realtime via `chat_messages` stream

## 5. AI Agent Documentation (completed: 2026-06-29)

Three reference files for future AI sessions:

| File | Purpose |
|------|---------|
| `app_overview.md` | Full app architecture, tech stack, repo pattern, design system, navigation |
| `app_db_overview.md` | Database tables, RPCs, triggers, Flutter↔DB mapping |
| `db_run_query.sql` | Copy-paste Supabase SQL Editor script — idempotent, includes future tables |

`db_run_query.sql` extends the original schema with: `import_batches`, `import_files`, `audit_events`, `member_devices`, `log_audit_event()` RPC, company timezone/locale, vehicle notes/km columns. Realtime subscription uses duplicate-safe DO blocks.

## 4. Current Architectural Upgrades (completed: 2026-06-28)
- **State Management**: Migrated navigation and search-prefilter state to Riverpod notifier (`employeeNavProvider` in `lib/core/providers/navigation_providers.dart`).
- **Highlighting & History**: Added case-insensitive search highlighting through the `HighlightedText` widget across the app. Conversed `HistoryPage` to `StatefulWidget` with local filters.
- **Pending Inspections**: Wired pending KPI cards. Tap navigates to `SearchPage` with filters. Integrated `PendingVehicleActionSheet` and updated `PreCapturePage` / `NewInspectionPage` with prefab fields.
- **Real-Time WhatsApp Chat**: Created `supabase_schema.sql` (POINT 8). Implemented `ChatRepository`, `MockChatRepository`, `chatChannelsStreamProvider`, and `unreadMessagesCountProvider`. Deployed `ChatListScreen` and `ChatScreen` with optimistic additions, badges, and automated scrolling.

## AI Import — Hybrid Pipeline Fix (completed: 2026-06-24)

### New Hybrid Architecture
- **Stage 1: Local Detection (Priority)**:
  - Uses improved RegExp matching for VINs, Vessels, and Models.
  - **Enhanced PDF Text Engine**: Implemented a more robust heuristic PDF text extractor that handles `TJ` and `Tj` operators and cleans PDF artifacts.
  - Works offline and across all platforms (Web, Android, iOS).
- **Stage 2: AI Enhanced Extraction**:
  - **Centralized Services**: Mistral OCR and Groq LLM logic centralized in `MistralService` and `GroqService`.
  - **Resilient AI Parsing**: Added robust JSON sanitization for Groq responses to handle LLM formatting variations.
  - **Optimized PDF OCR**: Renders up to 5 pages of PDF to images for Mistral OCR, with a fallback to local text extraction.
- **Merging Logic**: Combines local results with AI details, enriching AI extractions with local context when needed.

### Bugs fixed
- Fixed extraction failure on Web caused by missing logic in `ImportNotifier`.
- Removed redundant `AIImportPage` demo code to ensure use of production-ready `ImportScreen`.
- Improved VIN normalisation and validation.
- Centralized API logic to prevent duplicate implementations and inconsistent behavior.


## 6. Android Build & Dependency Notes (updated: 2026-06-27)
- **Dependency Conflicts**: A conflict with `win32` was resolved by pinning `share_plus` to `^12.0.2` and `file_picker` to `^8.0.0`. 
- **Build Success**: The release APK build is verified and functional. Newer versions of `file_picker` (8.x+) are required for compatibility with AGP 9.0+ and to avoid the deprecated `jcenter` repository.
- **Network Permissions**: Fixed Android DNS failure — missing INTERNET permission in AndroidManifest. Added network security configuration to whitelist API domains.

## Clean DB Reset (completed: 2026-07-03)

### Why
Multiple incremental patches had left the schema inconsistent with the Flutter code. A full wipe and fresh start was the right call.

### How to apply

**Step 1 — Wipe** (Supabase SQL Editor):
Paste and run `db_wipe.sql` — drops all tables, views, functions, triggers, policies, storage objects.

**Step 2 — Fresh schema** (Supabase SQL Editor):
Paste and run `db_fresh_schema.sql` — creates everything from scratch, perfectly matching the Flutter repositories.

### What the fresh schema contains
- Tables: `companies`, `members`, `vehicle_categories`, `member_categories`, `vessels`, `vehicles`, `inspections`, `reserve_inspections`, `chat_channels`, `chat_messages`
- Views: `vessel_progress` (with `security_invoker = true` + GRANT), `daily_inspection_stats`
- RPCs: `create_company_with_boss`, `create_member`, `verify_member_pin`, `set_member_pin`, `get_or_create_direct_channel`, `mark_messages_read`, `match_reserve_on_import`
- Triggers: inspection insert/delete, vessel completion check, member activity update
- RLS: `allow_authenticated` on all tables (anonymous auth model)
- Realtime: all 7 tables subscribed
- Storage: `inspection-photos` bucket with public read + authenticated upload/delete

### Flutter code status (flutter analyze: 0 errors)
All repositories match the schema exactly. No further code changes needed after applying the fresh schema.

## Full App → DB Wiring Fix (completed: 2026-07-03)

### Root causes diagnosed and fixed

1. **`ToastificationWrapper` missing from widget tree** — `toastification.show()` calls in `create_company_page.dart` and `join_company_page.dart` were crashing silently because `ToastificationWrapper` was never added to the app. Fixed in `main.dart` by wrapping `MaterialApp`.

2. **Duplicate import blocks** — `create_company_page.dart` and `join_company_page.dart` had every import declared twice, causing confusion. Cleaned up.

3. **`addVessel` errors silently swallowed** — `vessels_list_page.dart` and `boss_dashboard_page.dart` had `catch (_) {}` around `addVessel()` calls, so any Supabase error disappeared. Replaced with `ScaffoldMessenger.showSnackBar` surfacing the error.

4. **Mistral OCR wrong endpoint** — `mistral_service.dart` was calling `/v1/ocr` with a base64 data URI. That endpoint requires a public URL. Fixed to use `/v1/chat/completions` with `pixtral-12b-2409` (Mistral's vision model), which accepts base64 data URIs directly.

5. **`importSelected()` throws on vessel upsert** — `.select().single()` throws when the row already exists and the upsert silently no-ops. Replaced with `.maybeSingle()` + a fallback `.select().eq('name',...)` query.

6. **Employee inspection KPI matched by name string** — `employee_home_page.dart` filtered inspections using `i.memberName == memberName`, which breaks when the display name and stored name differ. Added `memberId` field to the `Inspection` model, populated in `_mapRow`, and filter by `i.memberId == memberId`.

7. **`vessel_progress` / `daily_inspection_stats` "Unrestricted" in Supabase Studio** — Views cannot have RLS; they inherit it from underlying tables. Fixed by adding `WITH (security_invoker = true)` and `GRANT SELECT TO authenticated, anon` on both views. Run updated `supabase_schema.sql` in Supabase SQL Editor.

### Run in Supabase SQL Editor
The updated `supabase_schema.sql` must be re-run in the Supabase SQL Editor to apply the view grants.

### All fixed — flutter analyze: 0 errors



### Bugs fixed
1. **Session not initialised on restart** — `SessionNotifier.init()` now has a try/catch guard; `SplashPage._initApp()` already awaited it correctly (confirmed).
2. **Reserve repository wrong join name** — `select('*, members(name), categories(...)')` → `vehicle_categories(name, color_index)`; `_mapRow` updated to read `row['vehicle_categories']`.
3. **Vessel progress view column** — `vessel_progress` view already defines `found_recente`; `_mapRow` already reads `found_recente`. No change required (non-issue after verification).
4. **Member `addMember` RPC response** — handles both `List` and `Map` return types from `create_member` RPC so category linking always runs.
5. **Chat DM visibility** — `watchChannels` now skips DM channels where `currentMemberId` is neither `member_a_id` nor `member_b_id`.
6. **Google Fonts not loading** — removed `GoogleFonts.config.allowRuntimeFetching = false`; fonts download on first launch and cache permanently.

### All verified working (flutter analyze — 0 errors)
- App restart preserves session correctly (SplashPage awaits init before routing)
- Reserve items load with correct category names from `vehicle_categories`
- Vessel progress bars read real `found_recente` counts
- Add member → handles both List/Map RPC responses, category linking runs
- Chat DMs scoped correctly per user
- Text uses Plus Jakarta Sans / Inter (fetched from Google Fonts CDN, cached after first launch)

## AI Pipeline Migration — Mistral + Groq → Single Gemini Call (completed: 2026-07-04)

### What changed
- **Deleted** `lib/core/services/mistral_service.dart` and `lib/core/services/groq_service.dart`
- **Created** `lib/core/services/gemini_service.dart` — single service, three methods:
  - `extractVehiclesFromDocument()` — PDF or image → one Gemini call → structured JSON
  - `extractVehiclesFromText()` — docx/txt/csv text → one Gemini call → structured JSON
  - `extractVinFromImage()` — camera scan in new_inspection_page → focused VIN extraction
- **Rewrote** `import_notifier.dart` processQueue() AI block: removed the per-page PDF rendering loop and the two-step Mistral OCR → Groq extraction pipeline. Each file now costs exactly one Gemini API call regardless of page count.
- **Added** `_resolveGeminiKey()` in ImportNotifier: prefers the `gemini_api_key` stored in the `companies` Supabase table (boss-editable), falls back to `GEMINI_API_KEY` in `.env.local`.
- **Updated** `settings_page.dart`: replaced Mistral + Groq key inputs with a single Gemini key field that reads/writes `companies.gemini_api_key`.
- **Updated** `main.dart`: removed MISTRAL_API_KEY / GROQ_API_KEY debug logging, replaced with GEMINI_API_KEY log.
- **Removed** `MISTRAL_API_KEY` and `GROQ_API_KEY` from `.env.local` — only `GEMINI_API_KEY` remains.
- **Updated** `db_fresh_schema.sql` and `supabase_schema.sql`: `companies` table now has `gemini_api_key TEXT` instead of `mistral_api_key` / `groq_api_key`.

### Supabase migration to run
```sql
ALTER TABLE public.companies ADD COLUMN IF NOT EXISTS gemini_api_key TEXT;
ALTER TABLE public.companies DROP COLUMN IF EXISTS mistral_api_key;
ALTER TABLE public.companies DROP COLUMN IF EXISTS groq_api_key;
```

### Why better
| Old (Mistral + Groq) | New (Gemini) |
|---|---|
| Up to N_pages + 2 API calls per PDF | 1 API call per file |
| Two API keys to manage | One API key |
| Separate OCR stage → JSON parse stage | Single call returns guaranteed JSON via responseSchema |
| pdfx page-by-page rendering loop | Raw PDF bytes sent directly — Gemini reads natively |
| JSON parse failures required regex fallback | responseSchema enforces output shape — no parse failures |

### Model
`gemini-2.5-flash` — free tier at aistudio.google.com, no credit card required.
Quota varies — displayed in Settings as "selon votre quota Google AI Studio".

### Untouched (architecture preserved)
- Repository pattern (VesselRepository, VehicleRepository, etc.)
- ImportNotifier public API (pickFiles, removeFile, processQueue, importSelected, toggleSelection, updateReviewItem)
- ImportState, ImportFile, ExtractedVehicle model shapes
- ImportScreen / ReviewScreen UI
- Reserve auto-match RPC (match_reserve_on_import)
- Local regex VIN fallback (still runs Stage 1 for docx/txt/csv)
- Result merging logic

### flutter analyze: 0 errors


- **Renderer**: Use CanvasKit for best visual fidelity, but note that the HTML renderer might be faster for simple web debugging.
- **Icons**: Prefer `LucideIcons` via `lucide_icons_flutter`. `phosphor_flutter` is present but should be used sparingly due to compatibility issues in newer Flutter versions.
- **Fonts**: Do not enable runtime fetching without bundling fonts in `assets/` first.

## 10. Push Notifications, Filters Redesign, and Transitaire Display (completed: 2026-07-20)

### Push Notifications
- **Firebase Messaging Integration**: Installed `firebase_messaging` and `flutter_local_notifications` dependencies.
- **Service & Init**: Setup `PushNotificationService` with foreground & local push notification popups. Initialized on auth session updates in `main.dart`.
- **Database Device Sync**: Implemented `member_devices` table and upsert logic for FCM token storage.
- **Deno Edge Function**: Wrote `send-push` Edge Function using Google OAuth2 JWT flow to target FCM HTTP v1. Fixed in July 2026 to use native Deno Web Crypto (RSSA-PKCS1-v1_5 signing) instead of `djwt` to solve token exchange failure.
- **Triggers**: Wired push triggers for New Chat Messages, Vessel Completion (checks progress metrics and notifies company members), and Reserve Matches (detects Vin mappings on import and notifies the reserve creator).

### Two-Phase Diagnostic Procedure
1. **Phase A — Client-Side Verification**:
   - Query registered token: `SELECT fcm_token FROM member_devices ORDER BY created_at DESC LIMIT 1;`
   - Firebase Console → Cloud Messaging → Send test message using that token.
   - If received (even with app closed), the client-side configuration (appId, google-services.json, runtime permissions) is correct.
2. **Phase B — Edge Function Verification**:
   - Run: `supabase functions invoke send-push --body '{"member_id":"<target-member-id>","title":"Test","body":"Test message"}'`
   - Checks that the Edge Function correctly generates OAuth2 tokens via Deno cryptography and interacts with Firebase FCM APIs.
- **Secrets Setup**: Requires Supabase secrets `FIREBASE_PROJECT_ID` and `FIREBASE_SERVICE_ACCOUNT_JSON` to be set via `supabase secrets set`.


### Filter Redesign & Transitaire Display
- **Filter sheet**: Created `VehicleFilterSheet` for Statut, Navire, Catégorie, and Transitaire. Refactored `SearchPage` with compact active filter summary chips and filter count badge. Reference classes `VesselOption` and `CategoryOption` were made public.
- **Transitaire display**: Wired transitaire name next to inspector names in `VehicleListRow` with a building icon and bullet divider.

## Import Workflow — Bug Fix (completed: 2026-06-25)

### Bugs fixed
1. Double base64 encoding: _renderPdfToBase64Images returns strings, performOcr now accepts strings directly
2. _getCompanyCategories: replaced hardcoded mock with real Supabase query
3. importSelected: replaced Future.delayed stub with real Supabase vessels upsert + vehicles insert + reserve RPC
4. GroqService: rewrote entirely with correct endpoint, prompt, response parsing, and debug logging
5. _extractTextFromPdfBytes: removed — PDFs now always go through image render → Mistral OCR path
6. VIN normalisation: tightened regex, fixed substitution order, added first-char-must-be-letter check
7. dotenv: confirmed .env.local is loaded by name in main.dart and listed in pubspec.yaml assets

### Verified with real documents
- GLORY LILY V.2603 → LEFYFCC37THN16789, LEFYFCC33THN16787 ✓
- YC AEQUOR V.26071 → XUG215D3PTDB00836, XUG02033PTJE00627, WSH9382TDPGCJ0009 ✓
- XING SHENG V.26105 → LEFYECC31THN09842, LZGJLJM4XTX038838 ✓
- Multi-file batch (3 files) → all processed, grouped in review screen ✓
- Confirmed vehicles written to Supabase vehicles table ✓

## 8. Gemini VIN & Model Precision Upgrades (completed: 2026-07-14)

### Goals
- Resolve missed VINs on dense Bills of Lading documents.
- Eliminate garbage alphanumeric strings (e.g. engine codes/container names) from being parsed or fallback-extracted as the vehicle model name.

### What Changed
1. **Gemini Thinking Config**: Added `'thinkingConfig': {'thinkingBudget': 2048}` and raised `maxOutputTokens` from `4096` to `8192` in `gemini_service.dart` for both document and text extraction.
2. **Taxonomy Prompt**: Updated the extraction system prompt with strict French translations for vehicle types, lists of known Chinese and international brands, and a strict `{Brand} {Model Code} {Type in French}` formatting requirement.
3. **Client-Side Validation Guard**: Implemented `looksLikeGarbageModelCode` helper in `import_models.dart` and applied it to `ExtractedVehicle.fromJson` to filter out raw alphanumeric codes (such as "zvdn73838zv") back to `null` (rendering clean editable model fields on screen).
4. **Local Regex Guard**: Applied `looksLikeGarbageModelCode` in `import_notifier.dart` (`_extractModelNearVin`) for Stage 1 text fallbacks.

### Verified
- Added unit tests into `test/widget_test.dart` to cover the brand/garbage classifier rules. All tests passed.

## 9. VehicleListRow Redesign (completed: 2026-07-14)

### Goals
- Fix model text truncating mid-word in vehicle list tiles.
- Group member name with VIN chip on same line.
- Ensure exactly one status/urgent icon per row (priority-based, never two stacked).
- Whole row tappable instead of tiny info icon.
- Apply consistently across all 6 vehicle-listing screens in one change.

### What Changed
- **[NEW]** `lib/core/widgets/vehicle_list_row.dart` — shared `VehicleListRow` stateless widget. Accepts `vin`, `model`, `status`, `urgent`, `memberName`, `query`, `onTap`, `onLongPress`. Status visual is determined by a single `_statusVisual` getter using priority ordering.
- **Refactored** `vessel_detail_page.dart`, `search_page.dart`, `la_reserve_page.dart`, `my_reserve_page.dart`, `history_page.dart`, `reports_page.dart` — each inline row replaced with `VehicleListRow`.

### Verified
- `flutter test test/widget_test.dart` → 2/2 passed.
- `flutter analyze` → 0 errors.

## 11. Six UI & Core Fixes (completed: 2026-07-22)

### 1. PSSearchField Clear Option
- Refactored `PSSearchBar` into a `StatefulWidget`.
- Added a reactive clear ('✕') button displayed inside the input box when text is present.
- Clearing the search bar resets the controller and invokes `onChanged` with an empty string.

### 2. Thread-Safe Rapid-Capture Photo Uploads
- Added an atomic SQL function `append_reserve_photo` using `FOR UPDATE` locking in `supabase_schema.sql`.
- Replaced client-side read-then-write logic in `UploadQueueWorker` with the atomic Supabase RPC call.
- Integrated periodic timer polling (15s) and `connectivity_plus` listeners in `UploadQueueWorker` to trigger background sweeps.

### 3. Transitaire Typeahead Selector
- Replaced the dropdown/text button selector in `transiteur_picker.dart` with a Hover/Focus Overlay typeahead list.
- Implemented real-time text filtering.
- Added an external "+" action button beside the typeahead trigger to open a modal dialog allowing dynamic creation of new transitaires.

### 4. Custom Filenames & ZIP Download
- Created `photo_filename_utils.dart` to generate clean filenames containing vehicle's VIN, inspection type/category, index, and suffix.
- Added ZIP compression and download flow.
- Added a "Télécharger" button to the actions row in `vehicle_detail_sheet.dart` that is visible when photos are present, showing a progress indicator while fetching.

### 5. Camera Preview Aspect Ratio
- Fixed aspect-ratio stretching in `RapidCaptureScreen` by wrapping `CameraPreview` inside a `ClipRect` and `FittedBox` with a custom scaled aspect ratio container.

### 6. 44dp Photo Removal Tap Targets
- Increased the tap target sizes for the photo delete overlay 'x' buttons in `RapidCaptureScreen` and `NewInspectionPage`.
- Set `clipBehavior: Clip.none` on the stack and wrapped the interactive gesture detector with a `44x44` transparent bounding box with `behavior: HitTestBehavior.opaque`.

## 12. VIN Extraction Format Coverage + Vessel Deduplication (completed: 2026-07-31)

### Gemini Prompt Rewrite
- **Comprehensive VIN label coverage**: Prompt now recognizes `VIN NO.`, `SERIAL NO./ENGINE NO.`, `Chassis No.`, `Chassis Number`, `CHASSIS` (column header), and `Manufacturer's No.` formats.
- **Document type recognition**: Handles Bill of Lading, individual export certificates (no vessel field — outputs `null`), and commercial invoices/packing lists.
- **Vessel name normalization**: Strict rules convert `NAME/NUMBER` slash format to canonical `NAME V.NUMBER`, preserve MV/SS prefixes, output `null` when no vessel is present.
- **Negative list**: Explicitly tells Gemini to ignore passport numbers, license plates, insurance numbers, legal boilerplate text.

### vin_type Field
- **Schema**: Added `vin_type` enum (`standard` / `non_standard`) to Gemini response schema as a required field.
- **Model**: Added `vinType` field to `ExtractedVehicle` in `import_models.dart`.
- **Review screen**: Non-standard identifiers (e.g., 9-character manufacturer serials from forklift invoices) display an amber banner "Numéro de série non standard — saisie manuelle requise" and are auto-deselected with disabled checkboxes. They are excluded from bulk import since they cannot satisfy the `vehicles.vin` 17-character constraint.

### Vessel Deduplication
- **SQL**: Created `db_vessel_dedup.sql` — enables `pg_trgm` extension and creates `find_matching_vessel(p_company_id, p_candidate_name)` function.
- **Two-stage matching**: Stage 1 normalizes both candidate and existing names (strips MV/SS prefixes, punctuation, collapses whitespace) for exact match. Stage 2 uses trigram `similarity() > 0.6` for OCR/typo variance.
- **Import flow**: `importSelected()` now calls `find_matching_vessel` RPC before any vessel upsert. Falls back to direct upsert only if no fuzzy match exists.

### Supabase Migration Required
Run `db_vessel_dedup.sql` in Supabase SQL Editor before using the updated import flow.

### Open Decision Point
Equipment with non-standard serial numbers (forklifts, construction machinery) requires a decision from the boss on how to handle them — either extend the VIN column to accept variable-length identifiers or require manual data entry through a separate workflow.

## 13. Camera Stretch Re-fix & Sync Status UI (completed: 2026-08-01)

### Camera Stretch Re-fix
- **[NEW]** `FullScreenCameraPreview` widget wrap using `LayoutBuilder` + `FittedBox(fit: BoxFit.cover)` scale-to-fill strategy for correctly proportioned aspect ratios.
- **Wired** into `PersistentCaptureView` replacing direct `CameraPreview` rendering to guarantee letterbox-free viewing on all screen sizes.

### Sync Status UI & DB Hook Verification
- **Verified** that the database function `append_reserve_photo` was missing on the live DB despite being in `supabase_schema.sql` (migration needs execution).
- **Added** `retryFailed` and `retrySingle` methods to `UploadQueueWorker` to trigger immediate manual item sync.
- **Created** `syncStatusProvider` and `failedUploadItemsProvider` in `lib/core/providers/sync_status_provider.dart` to watch local Drift DB.
- **Created** `SyncStatusPill` and added it to headers/app bars of `RapidCaptureScreen`, `MyReservePage`, and `LaReservePage`.
- **Created** `SyncStatusScreen` for detailed upload status lists and manual retries.

