# PortScan Project State & Context

> [!IMPORTANT]
> **Context Bridge for AI Agents**: This document details the current architectural state, critical runtime fixes, and development progress of the PortScan vehicle logistics application.

## 1. Core Architecture

### Technology Stack
- **Framework**: Flutter 3.44.2 (Stable)
- **Primary Packages**: `google_fonts`, `lucide_icons_flutter`, `fl_chart`, `flutter_animate`, `supabase_flutter` (pinned 2.14.1), `syncfusion_flutter_charts`, `share_plus`.
- **Styling**: Custom Design System in `lib/core/theme/` (`AppColors`, `AppSpacing`, `AppTypography`).
- **State Management**: Riverpod (`flutter_riverpod`).

### Navigation Flow
- **Entry**: `lib/main.dart` -> `SplashPage` -> `WelcomePage`.
- **Auth Shells**: 
  - `BossShell`: Admin/Manager view (Dashboard, Rapid Capture, Import, Reports, Settings).
  - `EmployeeShell`: Inspector view.
- **Adaptive UI**: `PSAdaptiveNav` handles Bottom Nav (Mobile) vs. Nav Rail (Desktop/Web), `ResponsiveContent` handles tablet/desktop layouts.

## 2. Critical Runtime Fixes

### White Screen Issue (Resolved 2026-06-23)
The app experienced a silent initialization hang on Web and Android. Fixed via:
1. **Google Fonts**: `GoogleFonts.config.allowRuntimeFetching = false` in `main()`.
2. **Supabase Compatibility**: Pinned `supabase_flutter` to version **2.14.1**.
3. **Error Boundaries**: Implemented `runZonedGuarded` and `FlutterError.onError` in `main.dart`.

### Core Library Desugaring for Android Release (Resolved 2026-08-15)
Added `coreLibraryDesugaringEnabled true` and `com.android.tools:desugar_jdk_libs:2.0.4` dependency in `android/app/build.gradle` to fulfill `flutter_local_notifications` requirement during `flutter build apk --release`.

## 3. Data Flow
- **Mode**: **Supabase backend** — all production screens read/write via Supabase repositories.
- **Mock data**: `lib/data/mock_data.dart` retained for widget tests only.
- **Supabase**: Initialized in `main.dart` with anonymous auth.

## 4. Backend & Sync Status
- Schema & migrations up to date with SQL scripts (`supabase_schema.sql`, `db_fresh_schema.sql`, `db_migration_notifications.sql`, `db_vessel_dedup.sql`).
- Diagnostic report created for push notifications (`push_notification_diagnostic.md`).

### Upload Queue Hang — "En cours d'envoi" Forever (Resolved 2026-08-16)
**Root cause**: `_uploadItem` in `upload_queue_worker.dart` had zero timeouts on any `await` — Supabase `storage.upload()`, `supabase.rpc()`, and `FlutterImageCompress.compressAndGetFile()` could all hang indefinitely. When "Tout réessayer" reset items to `pending`, the worker re-entered `_uploadItem`, set status to uploading, and got stuck again.

### Supabase Quota Limit & Base64 Bloat (Resolved 2026-10-23)
- **Root cause**: `addInspection` and `addReserveItem` previously fell back to storing multi-megabyte raw Base64 strings directly inside PostgreSQL JSONB table columns when Storage uploads had errors.
- **Fix in Flutter**:
  - Removed Base64 fallback in `inspection_repository.dart` and `reserve_repository.dart`.
  - Optimized camera compression in `persistent_capture_view.dart` (1280x1280 @ 75% quality ~150KB/photo).
- **Fix in Database**: Provided `supabase_reclaim_space.sql` to purge Base64 blobs, run `VACUUM FULL`, and verify storage bucket policies.

---

## 5. One-Click PV d'Expertise (Procès-Verbal) — Boss Only (Added 2026-10-30)

### Overview
Automated official 2-page PDF Procès-Verbal d'Expertise (Annexe VII, Mines Algérie) generation workflow, strictly accessible to Boss role users (`session.role == 'boss'`).

### Database Changes (`supabase_schema.sql`)
1. **`vehicles.owner_name`**: Added column to store extracted/reviewed vehicle owners.
2. **`inspections.color` & `reserve_inspections.color`**: Added color columns to capture inspection colors.
3. **`vehicle_model_specs`**: Technical reference templates ("Fiches Modèles") stored per company:
   - `id`, `company_id`, `name`, `aliases` (text[]), `specs` (JSONB with 25 technical fields), `created_at`, `updated_at`.
4. **`pv_reports`**: Historical record of generated PVs:
   - `id`, `company_id`, `source_type` ('inspection' | 'reserve'), `source_id`, `vin`, `pv_number`, `model_spec_id`, `fields` (JSONB snapshot), `photos` (JSONB snapshot with rotation), `pdf_path`, `generated_by`, timestamps.
5. **Storage Bucket `pv-reports`**: Private bucket with RLS policies allowing company members to read/write their company's documents; clients download via 5-minute signed URLs.

### Python Report Service (`portscan-report-service/`)
- **Engine**: FastAPI microservice using `docxtpl` for templating and headless LibreOffice (`soffice --headless --convert-to pdf`) for 2-page PDF conversion.
- **Endpoints**:
  - `POST /generate-pv`: Accepts JSON payload with `member_id`, `source_type`, `source_id`, `model_spec_id`, `fields`, and `photos` (with rotation 0/90/180/270). Downloads photos, generates DOCX, converts to PDF, uploads to Supabase `pv-reports`, saves row in `pv_reports`, and returns raw PDF.
  - `GET /pv-template-check`: Health check inspecting template tags and images.
  - `GET /health`: Service liveness check.
- **Template Status**:
  - Official reference document: `docs/reference/Amine,MCE(1541).pdf`.
  - Production & Development template: `templates/pv_template.docx` and `templates/pv_template.dev.docx` generated via `scripts/make_official_template.py`, replicating `Amine,MCE(1541).pdf` with pixel precision:
    - Official Algerian national emblems (left and right).
    - Centered Arabic state header (`الجمهورية الجزائرية الديمقراطية الشعبية`), `Administration des mines`, and `Annexe VII`.
    - Exact 14-line technical specifications table layout.
    - Automated legal strikethrough runs (`A subis / n'a pas subi`, `est conforme / non conforme`).
    - Conclusions table with borders, `ANNEE DE PRODUCTION`, and highlighted legal warning.
    - Signatures block with city/date beside the authentic official stamp and signature (`templates/assets/official_stamp.png`).
    - Page 2: 2x2 grid of 4 distinct framed photos (`chassis`, `exterior`, `km`, `plaque`) with individual borders and separator margins, fitted to 88x120 mm to guarantee strict 2-page pagination without overflow.
  - Template verification endpoint: `GET /pv-template-check` confirms `real` template with `unknown_tags: []` and `missing_tags: []`.
  - Unit tests: 7/7 tests passing in `tests/test_pv.py` (`pytest tests/test_pv.py -v`).
  - Production guide for boss: `docs/PV_TEMPLATE_GUIDE_FR.md`.
- **Environment Variables**:
  - `REPORT_SERVICE_URL`: Base URL (default `http://localhost:8000`).
  - `REPORT_SERVICE_API_KEY`: Authentication bearer token.

### Flutter Implementation (`lib/features/pv/`)
1. **Fiches Modèles (`vehicle_model_specs`)**:
   - `lib/features/pv/models/pv_fields.dart`: Registry of 25 specification fields (`kPvSpecFields`), 4 sections (`PvSection`), non-spec keys (`kPvKeys`), and defaults (`PvInitialDefaults`).
   - `lib/features/pv/utils/pv_alias_utils.dart`: Normalization (strip accents, generic vehicle words), exact matching, and token overlap suggestion algorithms.
   - `lib/features/pv/screens/model_specs_list_screen.dart` & `model_spec_form_screen.dart`: Complete CRUD interface with search, AI extraction from photo (`GeminiService.extractVehicleSpecs`), duplicate, and delete.
   - Entry point: Added « Fiches modèles » tile in Boss Settings (`lib/presentation/boss/settings_page.dart`).
2. **Bill of Lading Owner Extraction**:
   - Updated `GeminiService` extraction prompt to skip bank notify parties (e.g., "BANQUE NATIONALE D'ALGERIE") and capture genuine owners (e.g. from "POUR LE COMPTE DE ...").
   - Review screen: Added inline owner editing and « Appliquer à tous les véhicules de ce document » checkbox.
   - Persisted to `vehicles.owner_name`.
3. **« Générer le PV » Screen (`GeneratePvScreen`)**:
   - Accessed via boss-only button in `VehicleDetailSheet`.
   - Responsive 2-column layout (Photos & Dossier / 25 Caractéristiques Techniques).
   - Auto-photo pool mapping (KM, Châssis, Plaque, Extérieur) with 90° interactive rotation, fallback slot picker modal, and clear slot.
   - AI Reading button (`GeminiService.extractPvPhotosData`) extracting odometer reading and VIN from photos.
   - Automatic Fiche Modèle matching with alias learning and prompt suggestion.
   - Duplicate VIN detection banner checking previous PVs.
   - Validation ensuring non-empty fields, warning dialog if photos are missing, and download/share bottom sheet upon generation.
   - **1-Click Test Auto-Fill**: « Remplir (Test) » action in AppBar and top card banner that populates all 25 specs, dossier fields, and auto-assigns photos from pool in 1 click for fast testing.
4. **PV History Tab (`PvHistoryTab`)**:
   - Embedded in Boss Reports page (`lib/presentation/boss/reports_page.dart`) with top segmented TabBar (`Inspections` | `PV d'Expertise`).
   - Search bar filtering by PV number, VIN, owner name, or model.
   - Card per PV showing PV number, date, status chip (`Conforme` / `Non conforme`), `PsVinChip`, owner, and model.
   - Action « Partager PDF » downloading signed PDF and sharing via system sheet.
   - Action « Régénérer » opening `GeneratePvScreen` in regeneration mode.
   - Tap on card opens read-only detailed inspection sheet (`_PvDetailSheet`) with full photo snapshot (with rotation), dossier details, conclusions, and 25 technical specs.

### Pending Database Migration (Optional for Persistence)
If the user has not yet run the SQL statements for `pv_reports` in Supabase:
- The Python report service runs in resilient mode: PDF generation and download will always succeed and return the generated 2-page document directly to the client.
- To enable archiving to history and Cloud Storage, run lines 622-660 of `supabase_schema.sql` in the Supabase SQL Editor.
