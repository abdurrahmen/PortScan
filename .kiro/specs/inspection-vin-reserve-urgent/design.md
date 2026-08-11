# Inspection VIN / Reserve Auto-Match / Urgent Flag — Bugfix Design

## Overview

Three independent bugs reduce reliability and usability of the PortScan app:

**Bug 1 — VIN Scanner**: `GeminiService.extractVinFromImage()` uses `maxOutputTokens: 32`
(may truncate the response), the MIME type is always hardcoded as `'image/jpeg'` (breaks HEIC/PNG
captures), and `_extractVinFromText()` only calls `firstMatch` on the whole string rather than
scanning each whitespace-separated token. When nothing is found the employee gets no feedback about
what Gemini actually returned.

**Bug 2 — Reserve Auto-Match**: `SupabaseReserveRepository.addReserveItem()` inserts into
`reserve_inspections` but never calls the `match_reserve_on_import` RPC. A VIN already present in
an active vessel's `vehicles` table therefore stays unmatched until the boss manually re-imports,
and the employee never sees the "Correspondance trouvée !" banner.

**Bug 3 — Urgent Flag UX**: Marking a vehicle urgent requires long-press → `VehicleFormSheet` →
toggle → save — no one-tap shortcut. Urgent-pending vehicles are only marked with a small
`alertTriangle` icon in the trailing area; they are not pinned to a dedicated section in
`SearchPage` or `VesselDetailPage` read-only view.

The fix strategy is: minimal targeted changes to `gemini_service.dart`,
`new_inspection_page.dart`, `vessel_detail_page.dart`, and `search_page.dart`. No new files, no
schema changes, no dependency additions.

---

## Glossary

- **Bug_Condition (C)**: The set of inputs or contexts that trigger one of the three bugs.
- **Property (P)**: The desired correct behaviour for inputs that satisfy C.
- **Preservation**: Existing behaviours that must remain unchanged by the fix.
- **isBugCondition**: Pseudocode predicate identifying a buggy input for a given bug.
- **extractVinFromImage**: Method in `GeminiService` (`lib/core/services/gemini_service.dart`)
  that sends a base64-encoded image to the Gemini API and returns the raw text response.
- **_extractVinFromText**: Private method in `_NewInspectionPageState`
  (`lib/presentation/employee/new_inspection_page.dart`) that parses VIN candidates out of an
  arbitrary text string.
- **_scanVin**: Method in `_NewInspectionPageState` that orchestrates the camera → Gemini → VIN
  fill flow.
- **addReserveItem**: Method in `SupabaseReserveRepository`
  (`lib/data/repositories/reserve_repository.dart`) that inserts a new `reserve_inspections` row.
- **match_reserve_on_import**: Supabase RPC that receives `p_company_id` and `p_vins` and marks
  matching `vehicles` rows; returns a list of `{vin, matched}` rows.
- **inline urgent toggle**: An `IconButton` with `LucideIcons.flame` placed directly on a vehicle
  `ListTile` (boss mode, `enAttente` status) enabling a single-tap urgent toggle.
- **Urgents section**: A pinned list section with a `🚨 Urgents` header and coloured background
  that appears above the normal vehicle list when at least one urgent-pending vehicle exists.
- **enAttente**: `VehicleStatus.enAttente` — the pending/not-yet-found state.

---

## Bug Details

### Bug 1 — VIN Scanner

The bug manifests across three related failure modes in the camera-to-VIN pipeline.

**Formal Specification:**

```
FUNCTION isBugCondition_Bug1(request)
  INPUT: request { imageBytes, fileExtension, geminiRawResponse }
  OUTPUT: boolean

  RETURN (request.maxOutputTokens < 64)
      OR (request.fileExtension NOT IN ['.jpg', '.jpeg']
          AND mimeType sent to Gemini = 'image/jpeg')
      OR (request.geminiRawResponse contains a valid 17-char VIN token
          but _extractVinFromText returns null)
      OR (request.geminiRawResponse is non-empty
          AND no VIN is found
          AND the raw text is NOT surfaced in the user-facing toast)
END FUNCTION
```

**Examples:**

- Employee scans a PNG plate on an iPhone → `mimeType` sent is `'image/jpeg'` → Gemini may
  misparse → VIN not found. Expected: detect `.png` extension, send `'image/png'`.
- Gemini returns `"vin: wba3a5c5xdf123456"` (lowercase, extra prefix) → strict regex on raw
  string finds nothing → employee sees generic error. Expected: tokenise, uppercase each token,
  match `WBA3A5C5XDF123456`.
- Gemini returns `"WBA3A5C5XDO12345G"` (O instead of 0, only 17 chars) → strict fails, relaxed
  never tried → employee sees generic error. Expected: relaxed pass with O→0 substitution yields
  `WBA3A5C5XD012345G`.
- Gemini returns `"PLATE OBSCURED"` after truncation at 32 tokens → employee has no idea what
  Gemini actually saw. Expected: toast shows "Aucun VIN détecté — Gemini: PLATE OB…".

### Bug 2 — Reserve Auto-Match

The bug manifests every time an employee saves a vehicle to the reserve via `addReserveItem()`.

**Formal Specification:**

```
FUNCTION isBugCondition_Bug2(reserveInsert)
  INPUT: reserveInsert { vin, companyId }
  OUTPUT: boolean

  sideEffects ← observeSideEffects(addReserveItem(reserveInsert))
  RETURN 'match_reserve_on_import' NOT IN sideEffects.rpcsCalled
END FUNCTION
```

**Examples:**

- Employee scans VIN `WBA3A5C5XDF123456`; that VIN exists in vessel "MSC ANNA" as `enAttente`.
  After `addReserveItem()` succeeds today, `reserve_inspections` row has `state = 'captured'` and
  `matched_to_vin = null` forever. Expected: RPC is called, `matched = true` returned, employee
  sees "Correspondance trouvée !", `reserve_inspections.state` becomes `'matched'`.
- Employee scans VIN `ABC12345678901234`; no matching vehicle exists. Expected: `addReserveItem()`
  succeeds, RPC returns `matched = false`, employee sees "Véhicule ajouté à la réserve ✓" as
  before.
- Network is intermittent: `addReserveItem()` succeeds but RPC throws. Expected: employee still
  sees "Véhicule ajouté à la réserve ✓" (insert was saved), no crash or blocking error.

### Bug 3 — Urgent Flag UX

The bug manifests in three UI contexts.

**Formal Specification:**

```
FUNCTION isBugCondition_Bug3(context)
  INPUT: context { viewMode, vehicleList }
  OUTPUT: boolean

  urgentPending ← vehicleList WHERE (urgent = true AND status = enAttente)

  RETURN (context.viewMode = 'boss_vessel_detail'
          AND NO inlineFlameButton ON enAttente rows IN renderedUI(context))
      OR (context.viewMode = 'employee_search'
          AND urgentPending IS NOT EMPTY
          AND NO '🚨 Urgents' sectionHeader IN renderedUI(context))
      OR (context.viewMode = 'employee_vessel_detail'
          AND urgentPending IS NOT EMPTY
          AND NO '🚨 Urgents' sectionHeader IN renderedUI(context))
END FUNCTION
```

**Examples:**

- Boss views vessel with vehicles `[{vin: A…, urgent: false, status: enAttente}]` → no inline
  flame button visible → boss must long-press + open form. Expected: flame `IconButton` on row.
- Employee opens SearchPage, vehicle `X… (urgent=true, enAttente)` buried in "MSC ANNA" group.
  Expected: "🚨 Urgents" banner at top with red/orange background, then normal grouped list below.
- VesselDetailPage (read-only), 2 urgent+enAttente vehicles → both have small `alertTriangle`
  icon but no dedicated section. Expected: "🚨 Urgents" section pinned at top of list.

---

## Expected Behavior

### Preservation Requirements

**Bug 1 — Unchanged Behaviors:**
- WHEN Gemini returns a clean 17-character uppercase VIN with no surrounding text, the system
  SHALL continue to detect and populate the VIN field correctly (existing happy path).
- WHEN the user manually types a VIN, the VIN field SHALL continue to accept and validate it
  without invoking scan logic.
- WHEN an OCR error occurs (network failure, GeminiException), the existing error toast SHALL
  continue to appear and the VIN field SHALL remain unchanged.

**Bug 2 — Unchanged Behaviors:**
- WHEN the RPC call fails due to any error, `addReserveItem()` SHALL have already completed
  successfully; the row IS in `reserve_inspections` with `state = 'captured'`.
- WHEN the boss performs a manual import that calls `match_reserve_on_import` for a batch of VINs,
  the batch match logic SHALL continue to work correctly and SHALL NOT be affected by the per-item
  auto-match added here.
- WHEN the VIN is empty or the `categoryId` is missing, the existing validation error paths SHALL
  continue to behave as before.

**Bug 3 — Unchanged Behaviors:**
- WHEN the boss edits a vehicle via `VehicleFormSheet` (long press), the urgent toggle inside the
  form sheet SHALL continue to work as before.
- WHEN a vehicle's urgent flag is true but its status is NOT `enAttente` (already found/done), it
  SHALL NOT appear in the "🚨 Urgents" section.
- WHEN no vehicles are both urgent AND `enAttente`, the list SHALL display without any "🚨 Urgents"
  section header.
- The `_sortVehiclesList()` sort order within each section SHALL be preserved.

**Scope:**
- Bug 1: All non-scan flows (manual VIN entry, gallery-based photo picking, inspection submission)
  are completely unaffected.
- Bug 2: The reserve insert path for non-reserve inspections (`addInspection`) is unaffected.
- Bug 3: Non-urgent rows, non-`enAttente` rows, and the entire boss import/vessel management flow
  are unaffected.

---

## Hypothesized Root Cause

### Bug 1 — VIN Scanner

1. **Token Truncation (`maxOutputTokens: 32`)**: The Gemini free-form text response is capped at
   32 tokens. A 17-character VIN is one token, but any contextual prefix ("VIN: ") pushes the
   total over 32 tokens, causing the response to be truncated mid-string. Doubling to 64 gives
   ample headroom for the VIN and short surrounding text.

2. **Hardcoded MIME type**: `_scanVin()` always passes `'image/jpeg'` to `extractVinFromImage()`
   regardless of the actual image file. Modern Android and iOS can return `.png`, `.webp`, or
   `.heic` files from the camera picker. Gemini accepts those MIME types natively; sending the
   wrong one causes it to attempt JPEG decoding on a PNG/HEIC binary stream, potentially returning
   garbage or an error.

3. **Single `firstMatch` on the full string**: `_extractVinFromText` calls `strict.firstMatch` on
   the entire (uppercased) response string. If Gemini returns `"VIN: WBA3A5C5XDF123456"`, the
   word-boundary anchor `\b` prevents a match because `WBA…` is preceded by a space, not a
   word-boundary character adjacent to a non-word character. Splitting by whitespace and testing
   each token avoids the boundary ambiguity and handles multi-word responses robustly.

4. **No partial-result surfacing**: When `_extractVinFromText` returns `null`, the toast message
   is a static string — the employee has no feedback about what Gemini actually returned. Showing
   the first 50 characters of the raw response lets the employee manually transcribe it.

### Bug 2 — Reserve Auto-Match

5. **Missing RPC call after insert**: `SupabaseReserveRepository.addReserveItem()` ends with the
   `supabase.from('reserve_inspections').insert(…)` call and returns. The `match_reserve_on_import`
   RPC was only ever called from the boss import screen (`ImportNotifier`). No code path in the
   employee reserve submission flow calls it. The fix adds the RPC call immediately after a
   successful insert, inside `new_inspection_page.dart._submit()` where the `session.companyId`
   and `supabaseClient` are accessible.

### Bug 3 — Urgent Flag UX

6. **No inline toggle in `VesselDetailPage`**: The `ListTile` trailing area shows a read-only
   `alertTriangle` icon for urgent vehicles but has no `GestureDetector` or `IconButton` wrapping
   it. The only mutation path is the long-press `VehicleFormSheet`.

7. **Flat list in `SearchPage` and `VesselDetailPage`**: The `displayed` / `groupedByVessel` lists
   are built without any pre-processing step that segregates urgent-pending vehicles. The sort
   already elevates them to the top of each vessel group (via `_sortVehiclesList`), but there is no
   cross-vessel "Urgents" section and no dedicated header row.

---

## Correctness Properties

Property 1: Bug Condition — VIN Extraction Handles Tokens, Noise, and MIME Correctly

_For any_ camera image request where the bug condition holds (wrong MIME type, token-split needed,
or relaxed substitution needed), the fixed `_scanVin` + `_extractVinFromText` pipeline SHALL
return the correct 17-character VIN when one is present in the Gemini response, or SHALL display
the raw Gemini response (truncated to 50 chars) in the info toast when no VIN can be recovered.

**Validates: Requirements 2.1, 2.2, 2.3, 2.4, 2.5**

Property 2: Preservation — Clean VIN Response Still Works

_For any_ Gemini response that is already a clean 17-character uppercase VIN matching
`[A-HJ-NPR-Z0-9]{17}`, the fixed `_extractVinFromText` SHALL produce exactly the same result as
the original implementation, preserving the existing happy-path behaviour.

**Validates: Requirements 3.1, 3.2, 3.3**

Property 3: Bug Condition — RPC Always Called After Successful Reserve Insert

_For any_ reserve insert where `addReserveItem()` completes without throwing, the fixed `_submit()`
method in `new_inspection_page.dart` SHALL call `supabase.rpc('match_reserve_on_import',
params: {'p_company_id': companyId, 'p_vins': [vin]})` exactly once with the correct parameters.

**Validates: Requirements 2.6, 2.7, 2.8**

Property 4: Preservation — Reserve Insert Succeeds Even If RPC Fails

_For any_ reserve insert where `addReserveItem()` succeeds but the subsequent RPC call throws,
the fixed code SHALL NOT propagate the RPC exception to the employee; the row SHALL remain
persisted and the employee SHALL see a success toast (without the match indicator).

**Validates: Requirements 3.4, 3.6**

Property 5: Bug Condition — Inline Urgent Toggle Present on Boss enAttente Rows

_For any_ vehicle list rendered in boss `VesselDetailPage` (non-`isReadOnly`) that contains at
least one vehicle with `status == enAttente`, the fixed widget tree SHALL include an `IconButton`
with `LucideIcons.flame` on each such row, coloured red when `urgent == true` and grey when
`urgent == false`.

**Validates: Requirements 2.9, 2.10**

Property 6: Bug Condition — Urgent Section Pinned at Top in SearchPage and Read-Only VesselDetailPage

_For any_ displayed vehicle list in `SearchPage` or `VesselDetailPage` (read-only) that contains
at least one vehicle where `urgent == true && status == enAttente`, the fixed widget tree SHALL
render a "🚨 Urgents" section header with a red/orange background colour above the normal
vessel-grouped list, with all urgent-pending vehicles listed directly beneath it.

**Validates: Requirements 2.11, 2.12**

Property 7: Preservation — Non-Urgent Rows Unaffected

_For any_ vehicle list where no vehicle satisfies `urgent == true && status == enAttente`, the
fixed `VesselDetailPage` and `SearchPage` SHALL produce a widget tree identical to the original
(no "🚨 Urgents" header, no structural change to non-urgent rows).

**Validates: Requirements 3.7, 3.8, 3.9, 3.10**

---

## Fix Implementation

### Bug 1 — VIN Scanner

**File**: `lib/core/services/gemini_service.dart`

**Function**: `extractVinFromImage`

**Specific Changes**:
1. **Increase `maxOutputTokens`**: Change `'maxOutputTokens': 32` to `'maxOutputTokens': 64` in
   the `generationConfig` map inside `extractVinFromImage`.

---

**File**: `lib/presentation/employee/new_inspection_page.dart`

**Function**: `_scanVin`

**Specific Changes**:
2. **Derive real MIME type from file extension**: After `final XFile? file = await _picker.pickImage(…)`,
   add a helper that maps the file extension to the correct MIME type:
   ```dart
   String _mimeFromExtension(String path) {
     final ext = path.toLowerCase().split('.').last;
     switch (ext) {
       case 'png':  return 'image/png';
       case 'webp': return 'image/webp';
       case 'heic':
       case 'heif': return 'image/heic';
       default:     return 'image/jpeg';
     }
   }
   ```
   Pass `mimeType: _mimeFromExtension(file.path)` instead of hardcoded `'image/jpeg'`.

**Function**: `_extractVinFromText`

**Specific Changes**:
3. **Scan every token**: Replace the single `firstMatch` on the full string with a loop over
   `text.toUpperCase().split(RegExp(r'\s+'))`. For each token, apply strict regex first; if no
   token matches strict, apply relaxed regex with O→0/I→1/Q→0 substitution.
4. **Return first match found**: Return the first token that matches; return `null` only after all
   tokens are exhausted.

**Function**: `_scanVin` (toast on failure)

**Specific Changes**:
5. **Surface raw response**: When `vin == null`, pass the raw `vinText` (trimmed, max 50 chars) to
   the toast message:
   ```dart
   final preview = vinText.length > 50 ? '${vinText.substring(0, 50)}…' : vinText;
   PSToast.show(context,
     message: 'Aucun VIN détecté — Gemini : $preview',
     type: PSToastType.info);
   ```

---

### Bug 2 — Reserve Auto-Match

**File**: `lib/presentation/employee/new_inspection_page.dart`

**Function**: `_submit`

**Specific Changes**:
6. **Call RPC after successful addReserveItem**: Immediately after `await reserveRepo.addReserveItem(…)`
   succeeds, add:
   ```dart
   // Auto-match: fire-and-forget — never block the success toast
   try {
     final companyId = session.companyId;
     final result = await supabaseClient.rpc(
       'match_reserve_on_import',
       params: {'p_company_id': companyId, 'p_vins': [vin]},
     );
     final rows = result as List<dynamic>? ?? [];
     final matched = rows.any((r) => r['matched'] == true);
     if (!mounted) return;
     if (matched) {
       PSToast.show(context, message: 'Correspondance trouvée !', type: PSToastType.success);
     } else {
       PSToast.show(context, message: 'Véhicule ajouté à la réserve ✓');
     }
   } catch (_) {
     if (!mounted) return;
     PSToast.show(context, message: 'Véhicule ajouté à la réserve ✓');
   }
   ```
   Remove the existing unconditional `PSToast.show(context, message: 'Véhicule ajouté à la réserve ✓');`
   that immediately followed `addReserveItem` (it is now replaced by the conditional above).
7. **Import `supabaseClient`**: Add
   `import '../../data/repositories/repository_helpers.dart';` to `new_inspection_page.dart`.

---

### Bug 3 — Urgent Flag UX

**File**: `lib/presentation/boss/vessel_detail_page.dart`

**Function**: `itemBuilder` inside the `ListView.separated`

**Specific Changes**:
8. **Add inline flame `IconButton` on boss enAttente rows**: In the `trailing` `Row`, replace the
   read-only `alertTriangle` icon condition for urgent vehicles with an `IconButton`:
   ```dart
   if (v.status == VehicleStatus.enAttente && !widget.isReadOnly)
     IconButton(
       icon: Icon(
         LucideIcons.flame,
         color: v.urgent ? AppColors.error : AppColors.textMuted,
         size: 20,
       ),
       padding: EdgeInsets.zero,
       constraints: const BoxConstraints(),
       onPressed: () => ref
           .read(vehicleRepositoryProvider)
           ?.updateVehicle(vin: v.vin, urgent: !v.urgent),
     ),
   ```
   Keep the read-only `alertTriangle` icon for `isReadOnly` mode (preserved, unchanged).

9. **Add "🚨 Urgents" pinned section in `VesselDetailPage` read-only**: In the `data:` callback,
   split `displayedVehicles` into `urgentPending` and `rest`. If `urgentPending` is not empty and
   `widget.isReadOnly`, prepend a coloured section header and the urgent tiles above the normal
   `ListView.separated`. Boss mode already has the inline toggle (Change 8) so a separate section
   is not needed there.

**File**: `lib/presentation/employee/search_page.dart`

**Function**: `ListView.builder` itemBuilder in the `data:` callback

**Specific Changes**:
10. **Add "🚨 Urgents" pinned section in `SearchPage`**: Before building `groupedByVessel`,
    extract `urgentPending = displayed.where((v) => v.urgent && v.status == VehicleStatus.enAttente)`.
    If non-empty, prepend a special section header widget and the urgent vehicle tiles before the
    normal `ListView.builder` content. Implement using a `CustomScrollView` with `SliverList`
    sliver for the urgents section and the existing vessel-grouped list as a second sliver, or
    simply build a leading `Column` widget before the `Expanded` list.

---

## Testing Strategy

### Validation Approach

The testing strategy follows the two-phase bug-condition methodology:

1. **Exploratory** — write tests against the UNFIXED code that surface the bug as a test failure,
   confirming the root-cause hypothesis.
2. **Fix Checking** — run the same tests on the FIXED code and verify they pass.
3. **Preservation Checking** — run additional tests on both unfixed and fixed code, asserting
   identical behaviour for inputs outside the bug condition.

### Exploratory Bug Condition Checking

**Goal**: Demonstrate each bug concretely on unfixed code. Confirm the root-cause analysis. If a
test does NOT fail on unfixed code as expected, re-examine the hypothesis.

**Bug 1 Test Plan**: Call `_extractVinFromText` (or a testable wrapper) with inputs that expose
each failure mode. Run on unfixed code; observe failures:

1. **Token-split test (will fail on unfixed code)**: Input `"vin: wba3a5c5xdf123456"` — expected
   output `"WBA3A5C5XDF123456"` — unfixed returns `null` because the word-boundary regex fails to
   match across the prefix colon.
2. **Relaxed per-token test (will fail on unfixed code)**: Input `"WBA3A5C5XDO12345G"` (O instead
   of 0) — expected output `"WBA3A5C5XD012345G"` — unfixed may return `null` if firstMatch doesn't
   find a hit on the full string (boundary issue) and returns without relaxed fallback.
3. **MIME detection test (will fail on unfixed code)**: Given a file path `"image.png"`, the helper
   must return `'image/png'`; the hardcoded path always returns `'image/jpeg'`.
4. **maxOutputTokens test (will fail on unfixed code)**: Inspect the `body` map passed to
   `_sendRaw` — `generationConfig['maxOutputTokens']` must equal 64; unfixed has 32.

**Bug 2 Test Plan**: Mock `supabaseClient.rpc` and observe that it is NOT called in unfixed code:

5. **RPC not called after insert (will fail on unfixed code)**: Call `_submit()` with
   `_saveAsReserve = true`. Assert that `supabase.rpc('match_reserve_on_import', …)` was invoked.
   Unfixed code never calls it.

**Bug 3 Test Plan**: Render widgets and inspect tree on unfixed code:

6. **No flame button (will fail on unfixed code)**: Render `VesselDetailPage` in boss mode with
   one `enAttente` vehicle. Assert widget tree contains `IconButton` with `LucideIcons.flame`. Unfixed
   has no such widget.
7. **No urgents section in SearchPage (will fail on unfixed code)**: Render `SearchPage` with one
   `urgent=true, enAttente` vehicle. Assert text '🚨 Urgents' present in widget tree. Unfixed has
   none.

**Expected Counterexamples** (unfixed):
- `_extractVinFromText("vin: wba3a5c5xdf123456")` → `null` (expected `"WBA3A5C5XDF123456"`)
- `generationConfig['maxOutputTokens']` → `32` (expected `64`)
- RPC `match_reserve_on_import` call count after reserve insert → `0` (expected `1`)
- Widget tree of boss `VesselDetailPage` contains no `LucideIcons.flame` `IconButton`

---

### Fix Checking

**Goal**: Verify that for all inputs where the bug condition holds, the fixed code produces the
expected correct output.

**Pseudocode:**
```
FOR ALL request WHERE isBugCondition_Bug1(request) DO
  result ← _extractVinFromText_fixed(request.geminiRawResponse)
  ASSERT result = expected17CharVin OR rawResponseSubstringInToast
END FOR

FOR ALL reserveInsert WHERE isBugCondition_Bug2(reserveInsert) DO
  _submit_fixed(saveAsReserve: true, vin: reserveInsert.vin)
  ASSERT rpc('match_reserve_on_import') WAS called ONCE with correct params
  IF rpc returned matched=true THEN ASSERT toast = 'Correspondance trouvée !'
  IF rpc returned matched=false THEN ASSERT toast = 'Véhicule ajouté à la réserve ✓'
END FOR

FOR ALL context WHERE isBugCondition_Bug3(context) DO
  renderedTree ← buildUI_fixed(context)
  IF context.viewMode = 'boss_vessel_detail'
    THEN ASSERT renderedTree contains flameIconButton on each enAttente row
  IF context.viewMode IN ['employee_search', 'employee_vessel_detail_readonly']
    THEN ASSERT renderedTree contains '🚨 Urgents' section above normal list
END FOR
```

---

### Preservation Checking

**Goal**: Verify that for all inputs where the bug condition does NOT hold, the fixed code produces
identical output to the unfixed code.

**Pseudocode:**
```
FOR ALL request WHERE NOT isBugCondition_Bug1(request) DO
  ASSERT _extractVinFromText_original(request) = _extractVinFromText_fixed(request)
END FOR

FOR ALL reserveInsert WHERE NOT isBugCondition_Bug2(reserveInsert) DO
  // RPC is always called now — verify insert still succeeds and toast shown
  ASSERT addReserveItem_fixed succeeds AND row persisted
END FOR

FOR ALL context WHERE NOT isBugCondition_Bug3(context) DO
  // No urgent-pending vehicles → no urgents section; non-enAttente rows → no flame button
  ASSERT buildUI_original(context) structurally = buildUI_fixed(context)
END FOR
```

**Testing Approach**: Property-based testing (PBT) is used for preservation checking because:
- It generates many random VIN-like strings, ensuring no regression for clean inputs.
- It constructs varied vehicle lists (0 urgent, mixed statuses) to verify the UI remains identical
  when the urgents section should not appear.
- It provides strong guarantees across the full non-buggy input domain.

**Preservation Test Cases**:
1. **Clean VIN preservation**: Random uppercase 17-char strings matching `[A-HJ-NPR-Z0-9]{17}` —
   both original and fixed `_extractVinFromText` must return the same value.
2. **Non-reserve submit unchanged**: Calling `_submit()` with `_saveAsReserve = false` — the RPC
   call must NOT be made (it is only for reserve inserts).
3. **Non-urgent vehicle list — no urgents section**: Render `SearchPage` and `VesselDetailPage`
   with vehicle lists where no vehicle is both `urgent=true` and `enAttente` — no "🚨 Urgents"
   header present in fixed widget tree.
4. **Long-press form sheet still works**: Boss long-press on any vehicle still opens
   `VehicleFormSheet` with urgent toggle functional.
5. **RPC failure does not block insert**: When RPC throws, the reserve row is already persisted and
   the employee sees the standard success toast.

---

### Unit Tests

**Bug 1 — `_extractVinFromText`**
- Input `"WBA3A5C5XDF123456"` (already clean) → `"WBA3A5C5XDF123456"` (unchanged)
- Input `"vin: wba3a5c5xdf123456"` (lowercase + prefix) → `"WBA3A5C5XDF123456"`
- Input `"  \n WBA3A5C5XDF123456  "` (whitespace padding) → `"WBA3A5C5XDF123456"`
- Input `"WBA3A5C5XDO12345G"` (O→0 needed) → `"WBA3A5C5XD012345G"`
- Input `"NOT_FOUND"` → `null`
- Input `""` → `null`

**Bug 1 — `_mimeFromExtension`**
- `"photo.png"` → `"image/png"`
- `"photo.webp"` → `"image/webp"`
- `"photo.heic"` → `"image/heic"`
- `"photo.jpg"` → `"image/jpeg"`
- `"photo.jpeg"` → `"image/jpeg"`
- `"photo.JPEG"` → `"image/jpeg"` (case-insensitive)
- `"photo"` (no extension) → `"image/jpeg"` (safe default)

**Bug 1 — `extractVinFromImage` request body**
- Assert `generationConfig['maxOutputTokens']` == 64

**Bug 2 — `_submit` with reserve mode**
- Mock `addReserveItem` to succeed; mock RPC to return `[{vin: X, matched: true}]`
  → assert `match_reserve_on_import` called once; toast = "Correspondance trouvée !"
- Mock `addReserveItem` to succeed; mock RPC to return `[{vin: X, matched: false}]`
  → toast = "Véhicule ajouté à la réserve ✓"
- Mock `addReserveItem` to succeed; mock RPC to throw
  → toast = "Véhicule ajouté à la réserve ✓" (no crash)

**Bug 3 — Widget unit tests**
- Boss `VesselDetailPage` with 1 `enAttente` vehicle → flame `IconButton` present in tree
- Boss `VesselDetailPage` with 1 `enAttente` vehicle, all `urgent=false` → flame icon grey
- `VesselDetailPage` read-only, 2 urgent+enAttente → "🚨 Urgents" section header present
- `VesselDetailPage` read-only, 0 urgent → no "🚨 Urgents" header

### Property-Based Tests

- **PBT 1 (Property 2 — Preservation)**: Generate random clean VIN strings matching
  `[A-HJ-NPR-Z0-9]{17}`. Assert `_extractVinFromText(s) == s` for both original and fixed
  implementations.
- **PBT 2 (Property 1 — Fix Checking)**: Generate strings of the form `<prefix> <vin-with-noise>
  <suffix>` where the "VIN with noise" is a valid VIN with random O/I/Q substitutions. Assert
  fixed `_extractVinFromText` returns the corrected VIN.
- **PBT 3 (Property 4 — Preservation)**: Generate random `(vin, matched)` RPC responses including
  the case where the RPC throws. Assert that `addReserveItem` completion is always decoupled from
  the RPC outcome — the reserve row is always considered saved.
- **PBT 4 (Property 7 — Preservation)**: Generate vehicle lists where `urgent && enAttente` count
  == 0. Assert that the fixed `SearchPage` and `VesselDetailPage` widget trees contain no
  `"🚨 Urgents"` text widget.
- **PBT 5 (Property 6 — Fix Checking)**: Generate vehicle lists with at least one `urgent=true,
  enAttente` vehicle among N others. Assert fixed `SearchPage` widget tree contains
  `"🚨 Urgents"` text widget and that the urgent vehicles appear before non-urgent ones in the
  rendered order.

### Integration Tests

- **End-to-end VIN scan** (driver test): Launch app in employee mode, navigate to
  `NewInspectionPage`, tap scan, provide a mock camera image of a VIN plate → VIN field populated.
- **Reserve submit + match toast**: Employee submits a reserve item for a VIN that exists in an
  active vessel → "Correspondance trouvée !" toast visible.
- **Reserve submit + no match**: Employee submits a reserve item for an unknown VIN → standard
  success toast visible; no crash.
- **Boss urgent toggle**: Boss opens `VesselDetailPage`, taps flame icon on an `enAttente` row →
  icon colour changes immediately (optimistic UI) and the `vehicles` row in Supabase reflects
  `urgent = !previous`.
- **Urgents section in SearchPage**: Employee opens SearchPage with at least one urgent+pending
  vehicle in the result set → "🚨 Urgents" banner visible at top; tapping a vehicle in that
  section opens `PendingVehicleActionSheet` as expected.
