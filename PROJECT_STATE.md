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

## 3. Data Flow
- **Mode**: **Supabase backend** — all production screens read/write via Supabase repositories.
- **Mock data**: `lib/data/mock_data.dart` retained for widget tests only.
- **Supabase**: Initialized in `main.dart` with anonymous auth.

## 4. Backend & Sync Status
- Schema & migrations up to date with SQL scripts (`db_fresh_schema.sql`, `db_migration_notifications.sql`, `db_notification_triggers_only.sql`, `db_vessel_dedup.sql`).
- Diagnostic report created for push notifications (`push_notification_diagnostic.md`).
- Codebase finalized, synchronized, and prepared for release.
