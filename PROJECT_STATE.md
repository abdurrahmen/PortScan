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
**Root cause**: `_uploadItem` in `upload_queue_worker.dart` had zero timeouts on any `await` — Supabase `storage.upload()`, `supabase.rpc()`, and `FlutterImageCompress.compressAndGetFile()` could all hang indefinitely. When "Tout réessayer" reset items to `pending`, the worker re-entered `_uploadItem`, set status to `uploading`, and hit the same timeout-less await. No recovery mechanism existed for items stuck in `uploading` status (e.g., from app kill mid-upload).

**Fix applied**:
1. Added `.timeout(30s)` to image compression and Storage upload, `.timeout(15s)` to RPC call, `.timeout(60s)` outer safety-net per item.
2. Added `errorMessage` and `lastAttemptAt` columns to local Drift table (schema v1→v2 migration).
3. Catch blocks now persist real exception text; Sync Status screen displays it instead of bare "échec".
4. `_recoverStaleUploads()` resets any item stuck in `'uploading'` for >2 min back to `'pending'` — runs on worker start and each drain pass.

### Upload 403 "row-level security policy" Errors (Resolved 2026-08-17)
**Root cause**: Supabase access tokens expire after ~1 hour. Long Rapid Capture sessions exceed this, causing `StorageException: new row violates row-level security policy, statusCode: 403` on uploads attempted after token expiry.

**Fix applied**: Added `_ensureValidSession()` in `upload_queue_worker.dart`, called at the start of every `_processQueue()` drain pass. It checks `session.expiresAt` and proactively calls `auth.refreshSession()` if the token expires within 60 seconds, with a fallback to `auth.signInAnonymously()`. Auth state is logged before each Storage upload for diagnostics.