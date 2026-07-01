# PortScan — Application Overview (AI Agent Reference)

> **Purpose:** Single source of truth for AI agents working on this Flutter project. Read this file first, then `PROJECT_STATE.md` for the latest session notes, then `app_db_overview.md` for database details.

---

## 1. What PortScan Is

**PortScan** is a cross-platform Flutter app for a vehicle import/logistics company operating at a maritime port in Algeria. Field workers ("experts") locate vehicles in the port and photograph them. A remote boss manages the operation.

| Role | French UI label | Responsibility |
|------|-----------------|----------------|
| Boss | Patron / Administrateur | Dashboard, analytics, PDF import, team management, mark vehicles "Fait" |
| Employee | Employé(e) | Search vehicles, take photos, submit inspections, pre-capture to Réserve |

**Core workflow:**
1. Boss receives a Bill of Lading (PDF/photo) listing VINs for a vessel
2. Boss imports via AI pipeline (Mistral OCR → Groq LLM) → review → confirm → Supabase
3. Employees search, photograph (4 required photos), mark vehicles found
4. Boss monitors progress in real-time and marks completed vehicles as **Fait**

---

## 2. Tech Stack

| Layer | Technology |
|-------|------------|
| Framework | Flutter ≥ 3.22, null-safe, Material 3, light mode only |
| State | `flutter_riverpod` (StateNotifier + StreamProvider + FutureProvider) |
| Routing | Named routes in `main.dart` (no go_router yet) |
| Backend | Supabase (PostgreSQL + Realtime + Storage + anonymous Auth) |
| Local fallback | Mock repositories when no session |
| AI OCR | Mistral `mistral-ocr-latest` |
| AI extraction | Groq `llama-3.3-70b-versatile` |
| Charts | `syncfusion_flutter_charts`, `fl_chart` |
| Animations | `flutter_animate` |
| Toasts | `toastification` |
| Icons | `lucide_icons_flutter` |
| Fonts | Plus Jakarta Sans (headings), Inter (body), JetBrains Mono (VINs) — **runtime fetching disabled** |

**Critical runtime constraints (do not break):**
- `GoogleFonts.config.allowRuntimeFetching = false` in `main.dart`
- `supabase_flutter` pinned to **2.14.1** (2.15.0+ caused init hang)
- `.env.local` loaded at startup; keys: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `MISTRAL_API_KEY`, `GROQ_API_KEY`
- Android requires `INTERNET` permission in `AndroidManifest.xml`

---

## 3. Project Structure

```
lib/
├── main.dart                          # App entry, Supabase init, routes
├── core/
│   ├── services/
│   │   ├── session_service.dart       # Secure storage session + sessionProvider
│   │   ├── groq_service.dart          # Groq LLM extraction
│   │   └── mistral_service.dart       # Mistral OCR
│   ├── providers/
│   │   └── navigation_providers.dart  # employeeNavProvider (tab + search prefilter)
│   ├── theme/                         # app_colors, app_typography, app_theme, app_spacing
│   └── widgets/                       # All prefixed ps_* — see Design System below
├── data/
│   ├── models.dart                    # Domain models (Vehicle, Vessel, Member, etc.)
│   ├── mock_data.dart                 # Demo data for offline/mock mode
│   └── repositories/                  # Abstract + Mock + Supabase implementations
│       ├── vehicle_repository.dart
│       ├── vessel_repository.dart
│       ├── member_repository.dart
│       ├── category_repository.dart
│       ├── inspection_repository.dart
│       ├── reserve_repository.dart
│       └── chat_repository.dart
├── features/
│   ├── import/                        # AI import pipeline
│   │   ├── models/import_models.dart
│   │   ├── notifiers/import_notifier.dart
│   │   └── screens/import_screen.dart, review_screen.dart
│   └── chat/                          # WhatsApp-style messaging
│       └── screens/chat_list_screen.dart, chat_screen.dart
└── presentation/
    ├── auth/                          # splash → welcome → create/join → profile → PIN
    ├── boss/                          # BossShell + dashboard, vessels, reports, settings
    └── employee/                      # EmployeeShell + home, search, reserve, history
```

**Root documentation files:**
| File | Purpose |
|------|---------|
| `PROJECT_STATE.md` | Latest session progress, bugs fixed, architectural notes |
| `app_overview.md` | This file — app architecture for AI agents |
| `app_db_overview.md` | Database schema reference for AI agents |
| `db_run_query.sql` | Copy-paste SQL to create full Supabase schema |
| `supabase_schema.sql` | Same schema, maintained in-repo (may mirror db_run_query.sql) |

---

## 4. Navigation & Auth Flow

```
SplashPage (2s)
  ├─ no session          → WelcomePage
  ├─ company, no member  → SelectProfilePage
  └─ full session         → BossShell or EmployeeShell (by role)

WelcomePage
  ├─ Créer mon entreprise → CreateCompanyPage → SelectProfilePage
  └─ Rejoindre            → JoinCompanyPage   → SelectProfilePage

SelectProfilePage → PinEntryPage → /boss or /employee
```

**Session storage** (`SessionService` / `sessionProvider`):
- Stored in `flutter_secure_storage`: `companyId`, `memberId`, `role`, `name`, `joinCode`, `companyName`
- PIN is **never** stored client-side; verified via `verify_member_pin` RPC
- Supabase uses **anonymous auth** on startup (`signInAnonymously`)

**Boss tabs** (`BossShell`): Dashboard | Navires | Importer | Messages | Équipe | Rapports | Paramètres

**Employee tabs** (`EmployeeShell`): Accueil | Rechercher | Messages | Ma Réserve | Historique | Profil
- FAB: "Nouvelle inspection" (global, not on home content)
- `employeeNavProvider` controls tab index + search prefilter (vessel, status)

---

## 5. Repository Pattern (MANDATORY)

**All data access goes through Repository classes.** Screens and notifiers must NOT call Supabase or mock data directly.

```dart
// Pattern in every repository file:
final xxxRepositoryProvider = Provider<XxxRepository>((ref) {
  final session = ref.watch(sessionProvider);
  if (session == null) return MockXxxRepository();
  return SupabaseXxxRepository(supabase: Supabase.instance.client, companyId: session.companyId);
});
```

| Repository | Key methods | Stream providers |
|------------|-------------|------------------|
| `VehicleRepository` | `getVehicleByVin`, `updateVehicleStatus` | `vehiclesStreamProvider`, `vehiclesForVesselStreamProvider` |
| `VesselRepository` | `getVessels`, `addVessel`, `updateVesselStatus` | `vesselsStreamProvider` |
| `MemberRepository` | `getMembers`, `verifyPin`, `addMember` | `membersProvider` |
| `CategoryRepository` | CRUD categories + member assignments | — |
| `InspectionRepository` | submit inspections, history | `inspectionsStreamProvider` |
| `ReserveRepository` | pre-capture inventory | — |
| `ChatRepository` | channels, messages, DMs | `chatChannelsStreamProvider`, `unreadMessagesCountProvider` |

When adding features: always add Mock + Supabase implementations. UI should not change when swapping backends.

---

## 6. Vehicle System

### Types
| Type | French | VIN | Required photos |
|------|--------|-----|-----------------|
| `recente` | Récente | 17-char VIN | plaque, châssis, avant, arrière |
| `ancienne` | Ancienne | none | avant, compteur km, plaque, châssis |

### States (DB → UI)
| DB `state` | Dart `VehicleStatus` | French badge | Color |
|------------|---------------------|--------------|-------|
| `pending` | `enAttente` | En attente | amber |
| `found` | `trouve` | Trouvé | green |
| `done` | `fait` | Fait | blue |
| — (reserve) | `capture` | Capturé | purple |

**Urgent flag:** boss marks pending vehicles urgent → pinned to top of all lists with red `alert-triangle`.

**Réserve:** employees pre-capture vehicles not yet on a list. On boss import, `match_reserve_on_import` RPC auto-promotes matching VINs to **Trouvé**.

---

## 7. Design System (non-negotiable)

All custom widgets use `ps_` prefix: `PsButton`, `PsCard`, `PsInput`, `PsVinChip`, `PsNav`, etc.

**Colors** (`lib/core/theme/app_colors.dart`):
- Primary `#2563EB`, Background `#F8FAFC`, Surface `#FFFFFF`, Border `#E2E8F0`
- Text: `#0F172A` / `#64748B` / `#94A3B8`
- Success `#16A34A`, Warning `#F59E0B`, Error `#DC2626`

**Cards:** white, 1px border, 12px radius, no heavy shadows.

**VIN display standard:** Every vehicle list uses `PsVinChip` (last 6 chars + info button) → `VehicleDetailSheet` bottom sheet.

**Search highlighting:** All search results use `HighlightedText` widget — match bg `#FEF3C7`, text `#92400E`.

---

## 8. AI Import Pipeline

Location: `lib/features/import/`

**Hybrid two-stage extraction:**
1. **Local pass** — RegExp VIN detection, PDF text extraction (handles `Tj`/`TJ` operators), works offline
2. **AI pass** — PDF pages rendered to JPEG (`pdfx`, max 5 pages) → Mistral OCR → Groq structured JSON

**Flow:**
```
pickFiles() → processQueue() → review screen → importSelected()
  → upsert vessel → insert vehicles → match_reserve_on_import RPC
```

**VIN normalisation:** strip engine suffix (`/XXXXX`), OCR fixes (O→0, I→1, Q→0), first char must be letter.

**Edge cases handled:** cancellation (`resetState`), 0 results, partial errors, `PopScope` back interception.

---

## 9. Chat Feature

WhatsApp-style messaging in `lib/features/chat/`:
- **Group channel** "Groupe Général" auto-created with company
- **Direct messages** via `get_or_create_direct_channel` RPC
- Unread badge on nav tab via `unreadMessagesCountProvider`
- Realtime on `chat_messages` and `chat_channels`

---

## 10. Key Widgets Reference

| Widget | File | Purpose |
|--------|------|---------|
| `PsVinChip` | `ps_vin_chip.dart` | VIN display standard |
| `VehicleDetailSheet` | `vehicle_detail_sheet.dart` | Full vehicle info bottom sheet |
| `HighlightedText` | `highlighted_text.dart` | Search match highlighting |
| `AddVesselSheet` | `add_vessel_sheet.dart` | "Ajouter un navire" bottom sheet |
| `PendingVehicleActionSheet` | `pending_vehicle_action_sheet.dart` | "Que voulez-vous faire?" for pending vehicles |
| `PSAdaptiveNav` | `ps_nav.dart` | Bottom nav (mobile) / rail (desktop) |

---

## 11. Environment Setup

```bash
# Required in .env.local (also listed in pubspec.yaml assets):
SUPABASE_URL=https://xxx.supabase.co
SUPABASE_ANON_KEY=eyJ...
MISTRAL_API_KEY=...
GROQ_API_KEY=...
```

**Database:** Run `db_run_query.sql` in Supabase SQL Editor. See `app_db_overview.md`.

**Build:** `flutter run` (Android verified). Release APK builds successfully with pinned dependencies.

---

## 12. Conventions for AI Agents

1. **Read `PROJECT_STATE.md`** before starting; **update it** when finishing a session
2. **Repository pattern** for all new data access — Mock + Supabase
3. **Design system** — no color/font deviations
4. **French UI** — all user-facing strings in French
5. **Conventional Commits:** `feat(scope):`, `fix(scope):`, `refactor(scope):`, `chore(scope):`
6. **Do not commit** unless explicitly asked
7. **Test on real Android device** for features involving camera, file picker, network
8. **Minimize scope** — smallest correct diff; match existing code style

---

## 13. Known Gaps / Future Work

- RLS policies are permissive (`authenticated_all`) — tighten before production
- Employee shell hardcodes `'m2'` as fallback member ID in one place
- `go_router` mentioned in early spec but not yet adopted
- Push notifications table exists in DB (`member_devices`) but no Flutter integration yet
- Import batch tracking table exists in DB but not yet wired in Flutter

---

*Last updated: 2026-06-29*
