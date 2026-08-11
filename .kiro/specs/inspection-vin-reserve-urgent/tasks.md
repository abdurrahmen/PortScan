# Implementation Plan

## Overview

This task list follows the exploratory bugfix workflow for three independent bugs in the PortScan Flutter application: VIN scanner failures (Bug 1), reserve auto-match not triggering (Bug 2), and urgent-vehicle UX deficiencies (Bug 3). Tasks are ordered: explore bugs first with property-based tests on unfixed code, capture preservation baselines, then implement targeted fixes in `gemini_service.dart`, `new_inspection_page.dart`, `vessel_detail_page.dart`, and `search_page.dart`.

## Task Dependency Graph

```json
{
  "waves": [
    { "wave": 1, "tasks": ["1"] },
    { "wave": 2, "tasks": ["2"] },
    { "wave": 3, "tasks": ["3.1", "3.2", "3.3", "3.4", "3.5", "3.6", "3.7", "3.8"] },
    { "wave": 4, "tasks": ["3.9", "3.10"] },
    { "wave": 5, "tasks": ["4"] }
  ]
}
```

## Tasks

- [ ] 1. Write bug condition exploration tests (ALL THREE BUGS)
  - **Property 1: Bug Condition** - VIN Scanner, Reserve Auto-Match, and Urgent UI Bugs
  - **CRITICAL**: Write these tests BEFORE implementing any fix — they MUST FAIL on unfixed code
  - **DO NOT attempt to fix the test or the code when they fail**
  - **NOTE**: These tests encode the expected behavior — they will validate each fix when they pass after implementation
  - **GOAL**: Surface counterexamples that demonstrate each bug exists
  - **Scoped PBT Approach**: For deterministic bugs, scope properties to the concrete failing cases for reproducibility

  - **Bug 1 — VIN Scanner (isBugCondition_Bug1):**
    - Test 1a — Token-split: call `_extractVinFromText("vin: wba3a5c5xdf123456")` and assert result is `"WBA3A5C5XDF123456"`. Run on UNFIXED code → FAILS (returns `null`). Documents counterexample: `_extractVinFromText("vin: wba3a5c5xdf123456")` → `null` instead of `"WBA3A5C5XDF123456"`.
    - Test 1b — Relaxed fallback: call `_extractVinFromText("WBA3A5C5XDO12345G")` (O instead of 0) and assert result is `"WBA3A5C5XD012345G"`. Run on UNFIXED code → FAILS (no relaxed retry). Documents counterexample: `_extractVinFromText("WBA3A5C5XDO12345G")` → `null` instead of `"WBA3A5C5XD012345G"`.
    - Test 1c — MIME detection: call `_mimeFromExtension("image.png")` and assert result is `'image/png'`. Run on UNFIXED code → FAILS (hardcoded path returns `'image/jpeg'`).
    - Test 1d — maxOutputTokens: inspect the `generationConfig` map passed to `_sendRaw` and assert `generationConfig['maxOutputTokens'] == 64`. Run on UNFIXED code → FAILS (has 32).

  - **Bug 2 — Reserve Auto-Match (isBugCondition_Bug2):**
    - Test 2a — RPC not called: call `_submit()` with `_saveAsReserve = true`, mock `addReserveItem` to succeed. Assert `supabase.rpc('match_reserve_on_import', …)` was called exactly once. Run on UNFIXED code → FAILS (call count is 0). Documents counterexample: RPC call count → `0` (expected `1`).

  - **Bug 3 — Urgent Flag UX (isBugCondition_Bug3):**
    - Test 3a — No inline flame button: render `VesselDetailPage` in boss mode (non-`isReadOnly`) with at least one vehicle having `status == enAttente`. Assert widget tree contains `IconButton` with `LucideIcons.flame`. Run on UNFIXED code → FAILS (no such widget).
    - Test 3b — No urgents section in SearchPage: render `SearchPage` with at least one vehicle where `urgent=true` and `status == enAttente`. Assert text `'🚨 Urgents'` is present in the widget tree. Run on UNFIXED code → FAILS (no such text widget).
    - Test 3c — No urgents section in VesselDetailPage read-only: render `VesselDetailPage` with `isReadOnly=true` and at least one vehicle where `urgent=true` and `status == enAttente`. Assert `'🚨 Urgents'` section header is present. Run on UNFIXED code → FAILS.

  - Run all tests on UNFIXED code
  - **EXPECTED OUTCOME**: All tests FAIL (this is correct — it proves each bug exists)
  - Document all counterexamples found to understand root causes
  - Mark task complete when all tests are written, run, and failures are documented
  - _Requirements: 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 1.10_

- [ ] 2. Write preservation property tests (BEFORE implementing fix)
  - **Property 2: Preservation** - Clean VIN, Non-Reserve Submit, Non-Urgent UI Unchanged
  - **IMPORTANT**: Follow observation-first methodology — run UNFIXED code with non-buggy inputs first, observe outputs, then write tests asserting those outputs
  - **Observe before asserting:**
    - Observe: `_extractVinFromText("WBA3A5C5XDF123456")` → `"WBA3A5C5XDF123456"` on unfixed code (clean 17-char uppercase VIN → unchanged)
    - Observe: `_submit(saveAsReserve: false)` → no RPC call on unfixed code (non-reserve path untouched)
    - Observe: `SearchPage` with zero urgent+`enAttente` vehicles → no `'🚨 Urgents'` text in widget tree on unfixed code
    - Observe: `VesselDetailPage` boss mode with a non-`enAttente` vehicle → no flame button on unfixed code

  - **PBT — Bug 1 Preservation (Property 2):** Generate random uppercase 17-char strings matching `[A-HJ-NPR-Z0-9]{17}`. Assert `_extractVinFromText(s) == s` for both original and fixed implementations (clean happy-path strings must round-trip unchanged).
  - **PBT — Bug 2 Preservation (Property 4):** For non-reserve submits (`_saveAsReserve = false`), assert RPC `match_reserve_on_import` is never called. Also: when RPC throws, assert `addReserveItem` completion is decoupled — the row is considered saved and employee sees standard success toast (no crash, no blocking error).
  - **PBT — Bug 3 Preservation (Property 7):** Generate vehicle lists where the count of `(urgent=true AND status==enAttente)` vehicles is 0. Assert fixed `SearchPage` and `VesselDetailPage` widget trees contain no `'🚨 Urgents'` text widget (no structural change).

  - Run all preservation tests on UNFIXED code
  - **EXPECTED OUTCOME**: All tests PASS (this confirms baseline behavior to preserve after fix)
  - Mark task complete when tests are written, run, and passing on unfixed code
  - _Requirements: 2.1, 2.2, 2.3, 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8, 3.9, 3.10_

- [ ] 3. Fix all three bugs

  - [ ] 3.1 Fix Bug 1 — Increase `maxOutputTokens` in `gemini_service.dart`
    - In `lib/core/services/gemini_service.dart`, function `extractVinFromImage`, change `'maxOutputTokens': 32` to `'maxOutputTokens': 64` in the `generationConfig` map
    - _Bug_Condition: isBugCondition_Bug1(request) where request.maxOutputTokens < 64_
    - _Expected_Behavior: generationConfig['maxOutputTokens'] == 64 so the full 17-char VIN and short surrounding context are never truncated_
    - _Preservation: Clean 17-char VIN responses continue to be parsed and returned correctly_
    - _Requirements: 2.1, 3.1_

  - [ ] 3.2 Fix Bug 1 — Correct MIME type detection in `new_inspection_page.dart`
    - In `_scanVin`, after `final XFile? file = await _picker.pickImage(…)`, add the `_mimeFromExtension` helper:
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
    - Pass `mimeType: _mimeFromExtension(file.path)` to `extractVinFromImage()` instead of hardcoded `'image/jpeg'`
    - _Bug_Condition: isBugCondition_Bug1(request) where file extension != JPEG and mimeType sent = 'image/jpeg'_
    - _Expected_Behavior: actual file extension is detected and the correct MIME type is sent to Gemini_
    - _Preservation: JPEG/JPG files continue to send 'image/jpeg' as before_
    - _Requirements: 2.4, 3.1_

  - [ ] 3.3 Fix Bug 1 — Token-splitting and relaxed fallback in `_extractVinFromText`
    - In `_extractVinFromText`, replace the single `firstMatch` on the full string with a loop over `text.toUpperCase().split(RegExp(r'\s+'))`:
      - For each token, apply the strict regex `[A-HJ-NPR-Z0-9]{17}` first
      - If no token matches strict, apply the relaxed regex `[A-Z0-9]{17}` with O→0, I→1, Q→0 character substitutions
    - Return the first matching token; return `null` only after all tokens are exhausted
    - _Bug_Condition: isBugCondition_Bug1(request) where geminiRawResponse contains valid VIN token but _extractVinFromText returns null due to prefix/suffix or O/I/Q substitution needed_
    - _Expected_Behavior: every whitespace-separated token is tested with strict then relaxed regex; first match is returned_
    - _Preservation: Clean 17-char uppercase VIN strings (no surrounding text) still return the same result_
    - _Requirements: 2.2, 2.3, 3.1_

  - [ ] 3.4 Fix Bug 1 — Surface raw Gemini response in failure toast
    - In `_scanVin`, when `vin == null` after all parsing attempts, build a preview string:
      ```dart
      final preview = vinText.length > 50 ? '${vinText.substring(0, 50)}…' : vinText;
      PSToast.show(context,
        message: 'Aucun VIN détecté — Gemini : $preview',
        type: PSToastType.info);
      ```
    - Replace the existing static "Aucun VIN valide détecté. Saisissez-le manuellement." toast
    - _Bug_Condition: isBugCondition_Bug1(request) where no VIN found and raw Gemini response is not surfaced_
    - _Expected_Behavior: raw Gemini response (truncated to ≤50 chars) is shown in the info toast so the employee can manually transcribe_
    - _Preservation: When a VIN IS found, no failure toast is shown (unchanged flow)_
    - _Requirements: 2.5, 3.1, 3.3_

  - [ ] 3.5 Fix Bug 2 — Call `match_reserve_on_import` RPC after successful reserve insert
    - In `lib/presentation/employee/new_inspection_page.dart`, function `_submit`, immediately after `await reserveRepo.addReserveItem(…)` succeeds add the RPC call with try/catch:
      ```dart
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
    - Remove the existing unconditional `PSToast.show(context, message: 'Véhicule ajouté à la réserve ✓')` that followed `addReserveItem` (replaced by the conditional above)
    - Add necessary import for `supabaseClient` if not already present (`import '../../data/repositories/repository_helpers.dart'`)
    - _Bug_Condition: isBugCondition_Bug2(reserveInsert) where match_reserve_on_import RPC is NOT called after insert_
    - _Expected_Behavior: RPC is called exactly once with (p_company_id, p_vins=[vin]); matched=true → "Correspondance trouvée !" toast; matched=false → standard success toast; RPC throws → standard success toast (no crash)_
    - _Preservation: Non-reserve submits (_saveAsReserve = false) do not call the RPC; boss batch import via ImportNotifier is unaffected; existing validation error paths are unchanged_
    - _Requirements: 2.6, 2.7, 2.8, 3.4, 3.5, 3.6_

  - [ ] 3.6 Fix Bug 3 — Add inline flame `IconButton` on boss `enAttente` rows in `VesselDetailPage`
    - In `lib/presentation/boss/vessel_detail_page.dart`, inside `itemBuilder` of the `ListView.separated`, in the `trailing` `Row`:
      - Add an `IconButton` with `LucideIcons.flame` for rows where `v.status == VehicleStatus.enAttente && !widget.isReadOnly`:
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
      - Keep the existing read-only `alertTriangle` icon for `isReadOnly` mode (preserved, unchanged)
    - _Bug_Condition: isBugCondition_Bug3(context) where viewMode='boss_vessel_detail' AND no inlineFlameButton on enAttente rows_
    - _Expected_Behavior: flame IconButton present on every enAttente row in boss mode; red when urgent=true, grey when urgent=false; single tap toggles urgent via updateVehicle_
    - _Preservation: Long-press VehicleFormSheet path continues to work; non-enAttente rows and isReadOnly mode are unaffected_
    - _Requirements: 2.9, 2.10, 3.7_

  - [ ] 3.7 Fix Bug 3 — Add "🚨 Urgents" pinned section in `VesselDetailPage` read-only mode
    - In `lib/presentation/boss/vessel_detail_page.dart`, in the `data:` callback, split `displayedVehicles` into `urgentPending` (where `v.urgent && v.status == VehicleStatus.enAttente`) and `rest`
    - If `urgentPending` is not empty AND `widget.isReadOnly`, prepend a coloured section header widget and the urgent vehicle tiles above the normal `ListView.separated`
    - Section header must display `'🚨 Urgents'` text with a red/orange background colour
    - Urgent-pending vehicles are listed directly beneath the section header, above all other rows
    - _Bug_Condition: isBugCondition_Bug3(context) where viewMode='employee_vessel_detail' AND urgentPending is non-empty AND no '🚨 Urgents' section header_
    - _Expected_Behavior: '🚨 Urgents' section pinned at top of read-only list; all urgent+enAttente vehicles appear beneath it; normal vehicles follow_
    - _Preservation: When no vehicles are both urgent AND enAttente, no section header is added; non-urgent rows are structurally unchanged; _sortVehiclesList() order is preserved within each section_
    - _Requirements: 2.12, 3.8, 3.9, 3.10_

  - [ ] 3.8 Fix Bug 3 — Add "🚨 Urgents" pinned section in `SearchPage`
    - In `lib/presentation/employee/search_page.dart`, in the `data:` callback before building `groupedByVessel`:
      - Extract `urgentPending = displayed.where((v) => v.urgent && v.status == VehicleStatus.enAttente).toList()`
      - If `urgentPending` is not empty, prepend a "🚨 Urgents" section header widget with a red/orange background and the urgent vehicle tiles before the normal vessel-grouped list content
      - Implement using a `CustomScrollView` with `SliverList` for the urgents section and the existing vessel-grouped list as a subsequent sliver, or prepend a leading `Column` widget before the `Expanded` list
    - _Bug_Condition: isBugCondition_Bug3(context) where viewMode='employee_search' AND urgentPending non-empty AND no '🚨 Urgents' section header_
    - _Expected_Behavior: '🚨 Urgents' section pinned at top of SearchPage list; all urgent+enAttente vehicles listed beneath header; normal vessel-grouped list follows below_
    - _Preservation: When no vehicles are both urgent AND enAttente, only the normal grouped list is rendered; non-urgent/non-enAttente rows are structurally unchanged_
    - _Requirements: 2.11, 3.8, 3.9, 3.10_

  - [ ] 3.9 Verify bug condition exploration tests now pass (after fix)
    - **Property 1: Expected Behavior** - VIN Scanner, Reserve Auto-Match, and Urgent UI Bugs
    - **IMPORTANT**: Re-run the SAME tests from task 1 — do NOT write new tests
    - The tests from task 1 encode the expected behavior for all three bugs
    - When these tests pass, they confirm the expected behavior is satisfied
    - Run all bug condition tests from step 1 on the FIXED code
    - **EXPECTED OUTCOME**: All tests PASS (confirms all three bugs are fixed)
    - _Requirements: 2.1, 2.2, 2.3, 2.4, 2.5, 2.6, 2.7, 2.8, 2.9, 2.10, 2.11, 2.12_

  - [ ] 3.10 Verify preservation tests still pass (after fix)
    - **Property 2: Preservation** - Clean VIN, Non-Reserve Submit, Non-Urgent UI Unchanged
    - **IMPORTANT**: Re-run the SAME tests from task 2 — do NOT write new tests
    - Run all preservation property tests from step 2 on the FIXED code
    - **EXPECTED OUTCOME**: All tests PASS (confirms no regressions in any of the three bugs)
    - Confirm all tests still pass after fix (no regressions)
    - _Requirements: 3.1, 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.8, 3.9, 3.10_

- [ ] 4. Checkpoint — Ensure all tests pass
  - Run the full test suite (unit tests, PBT tests, widget tests)
  - Ensure all tests pass. Ask the user if any questions arise about ambiguous behavior.
  - Confirm: Bug 1 exploration tests pass, Bug 2 exploration test passes, Bug 3 exploration tests pass
  - Confirm: All preservation property tests still pass
  - Confirm: No existing unrelated tests regressed

## Notes

- All fix sub-tasks (3.1–3.8) are in `lib/core/services/gemini_service.dart`, `lib/presentation/employee/new_inspection_page.dart`, `lib/presentation/boss/vessel_detail_page.dart`, and `lib/presentation/employee/search_page.dart` — no new files, no schema changes, no new dependencies.
- Property-based tests use the observation-first methodology: run unfixed code for non-buggy inputs, observe actual outputs, then write assertions to lock in that behaviour.
- If exploration tests (task 1) unexpectedly pass on unfixed code, re-examine the bug hypothesis before proceeding — do not skip ahead to the fix.
- The RPC call in 3.5 is fire-and-forget wrapped in try/catch: the employee-facing result is never blocked by RPC latency or failure.
- The `_sortVehiclesList()` sort order from `SupabaseVehicleRepository` must be preserved within both the "🚨 Urgents" section and the normal list (requirement 3.10).
