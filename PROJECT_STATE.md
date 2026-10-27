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
  - `EmployeeShell`: Inspector view.
- **Adaptive UI**: `PSAdaptiveNav` handles Bottom Nav (Mobile) vs. Nav Rail (Desktop/Web).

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
- Schema & migrations up to date with SQL scripts (`db_fresh_schema.sql`, `db_migration_notifications.sql`, `db_notification_triggers_only.sql`, `db_vessel_dedup.sql`).
- Diagnostic report created for push notifications (`push_notification_diagnostic.md`).
- Codebase finalized, synchronized, and prepared for release.

### Upload Queue Hang — "En cours d'envoi" Forever (Resolved 2026-08-16)
**Root cause**: `_uploadItem` in `upload_queue_worker.dart` had zero timeouts on any `await` — Supabase `storage.upload()`, `supabase.rpc()`, and `FlutterImageCompress.compressAndGetFile()` could all hang indefinitely. When "Tout réessayer" reset items to `pending`, the worker re-entered `_uploadItem`, set status to uploading, and got stuck again.

### Supabase Quota Limit & Base64 Bloat (Resolved 2026-10-23)
- **Root cause**: `addInspection` and `addReserveItem` previously fell back to storing multi-megabyte raw Base64 strings directly inside PostgreSQL JSONB table columns when Storage uploads had errors. With ~20MB per inspection, ~25-30 inspections filled the 500MB free PostgreSQL disk limit.
- **Fix in Flutter**:
  - Removed Base64 fallback in [inspection_repository.dart](file:///home/fuzz/Desktop/flutter_test/expertise_manager/lib/data/repositories/inspection_repository.dart) and [reserve_repository.dart](file:///home/fuzz/Desktop/flutter_test/expertise_manager/lib/data/repositories/reserve_repository.dart).
  - Optimized camera compression in [persistent_capture_view.dart](file:///home/fuzz/Desktop/flutter_test/expertise_manager/lib/core/camera/persistent_capture_view.dart) (1280x1280 @ 75% quality ~150KB/photo, allowing ~7,000 photos in 1GB Supabase Storage).
  - Included storage errors in offline queue detection in [vehicle_inspection_capture_screen.dart](file:///home/fuzz/Desktop/flutter_test/expertise_manager/lib/features/inspection/screens/vehicle_inspection_capture_screen.dart).
- **Fix in Database**: Provided [supabase_reclaim_space.sql](file:///home/fuzz/Desktop/flutter_test/expertise_manager/supabase_reclaim_space.sql) to diagnose table sizes, purge Base64 blobs, run `VACUUM FULL`, and verify storage bucket policies.
