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
- **Mode**: Currently using **Mock Data** (`lib/data/mock_data.dart`) for internal testing.
- **Supabase**: Dependency present (`2.14.1`), but `Supabase.initialize` is not yet called in the codebase.

## 4. Current Work in Progress
- [ ] **State Management**: Moving from literal lists in shells to a more robust state management approach (currently using `setState` in shells).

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

## 7. Technical Constraints & Tips
- **Renderer**: Use CanvasKit for best visual fidelity, but note that the HTML renderer might be faster for simple web debugging.
- **Icons**: Prefer `LucideIcons` via `lucide_icons_flutter`. `phosphor_flutter` is present but should be used sparingly due to compatibility issues in newer Flutter versions.
- **Fonts**: Do not enable runtime fetching without bundling fonts in `assets/` first.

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
