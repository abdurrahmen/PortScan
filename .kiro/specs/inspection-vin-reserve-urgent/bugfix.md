# Bugfix Requirements Document

## Introduction

This document covers three bugs in the PortScan Flutter application affecting the employee VIN-scan workflow, the reserve item matching flow, and the urgent-vehicle visibility/management experience. Together these bugs reduce reliability for employees scanning VINs on the dock, cause the boss and employees to miss reserve matches until a manual import is triggered, and bury urgent priority information behind an unnecessary deep-press interaction.

---

## Bug Analysis

### Current Behavior (Defect)

**Bug 1 — VIN Scanner Fails to Detect VINs in `new_inspection_page.dart`**

1.1 WHEN an employee taps the scan button and the camera photo is sent to `GeminiService.extractVinFromImage()`, THEN the system uses `maxOutputTokens: 32`, which may truncate the Gemini response and cause a partial or empty VIN to be returned.

1.2 WHEN Gemini returns the VIN in lowercase letters or with surrounding whitespace/extra text, THEN the system fails to match the strict `[A-HJ-NPR-Z0-9]{17}` regex (applied only after `.toUpperCase()` on the raw response) and finds no VIN, even though a valid VIN is present in the response.

1.3 WHEN the strict 17-character regex fails, THEN the system does NOT attempt relaxed parsing before giving up, even though a relaxed fallback (`[A-Z0-9]{17}`) with character substitution is defined in `_extractVinFromText()`.

1.4 WHEN the camera captures an image on a device that saves in a format other than JPEG (e.g., HEIC or PNG), THEN the system sends `'image/jpeg'` as the MIME type regardless, which may cause Gemini to reject or misparse the image.

1.5 WHEN no VIN is detected, THEN the system shows only "Aucun VIN valide détecté. Saisissez-le manuellement." without displaying the raw Gemini response or any partial result, preventing the employee from manually verifying what was seen.

**Bug 2 — Reserve Add Does Not Auto-Match Against Existing Vehicles**

1.6 WHEN an employee saves a vehicle to the reserve via `reserveRepo.addReserveItem()`, THEN the system inserts the row into `reserve_inspections` with `state = 'captured'` and NEVER calls the `match_reserve_on_import` Supabase RPC, so the reserve item remains unmatched even if the VIN already exists in the `vehicles` table.

1.7 WHEN the VIN submitted to the reserve already exists as a pending vehicle in an active vessel, THEN the system shows no confirmation to the employee — the "Correspondance trouvée !" green banner never appears because the match state is never updated at insert time.

**Bug 3 — Urgent Flag Is Buried — No Quick Toggle and No Pinned Urgent Section**

1.8 WHEN a boss wants to mark a vehicle as urgent from the vessel detail page, THEN the system requires long-press → open `VehicleFormSheet` → toggle the urgent switch → save — there is no one-tap shortcut on the vehicle list row.

1.9 WHEN an employee views the vehicle list in `SearchPage`, THEN the system displays a small `alertTriangle` icon in the trailing area of urgent-pending vehicles but does NOT pin them at the top in a separate labelled section, forcing the employee to scan the entire list to find urgent items.

1.10 WHEN an employee views a vessel's vehicle list via `VesselDetailPage` (read-only mode), THEN the system displays the alert icon but does NOT visually separate urgent-pending vehicles with a prominent banner or dedicated section header.

### Expected Behavior (Correct)

**Bug 1 — VIN Scanner**

2.1 WHEN a camera photo is sent to `GeminiService.extractVinFromImage()`, THEN the system SHALL use `maxOutputTokens` of at least 64 to ensure the full 17-character VIN and any short surrounding context are never truncated.

2.2 WHEN Gemini returns the VIN text in any casing or with surrounding whitespace or extra words, THEN the system SHALL strip the response, normalise it to uppercase, and match the strict regex against every whitespace-separated token before concluding no VIN was found.

2.3 WHEN the strict 17-character regex finds no match, THEN the system SHALL automatically retry with the relaxed regex (`[A-Z0-9]{17}`) and apply `O→0`, `I→1`, `Q→0` substitutions before returning `null`.

2.4 WHEN reading the captured image file, THEN the system SHALL detect the actual file extension (or image header) and pass the correct MIME type (`'image/png'`, `'image/webp'`, etc.) to `extractVinFromImage()` instead of always hardcoding `'image/jpeg'`.

2.5 WHEN no valid VIN is extracted after all parsing attempts, THEN the system SHALL display the raw Gemini response text (truncated to ≤ 50 characters) alongside the "Aucun VIN détecté" message so the employee can read off the partial result manually.

**Bug 2 — Reserve Auto-Match**

2.6 WHEN a reserve item is successfully inserted, THEN the system SHALL immediately call the `match_reserve_on_import` Supabase RPC with `p_company_id` and `p_vins = [vin]` to attempt an automatic match against the `vehicles` table.

2.7 WHEN `match_reserve_on_import` returns `matched = true` for the submitted VIN, THEN the system SHALL display a success confirmation that indicates a matching vehicle was found (e.g., "Correspondance trouvée !" banner/toast) to the employee immediately after saving.

2.8 WHEN `match_reserve_on_import` returns `matched = false`, THEN the system SHALL display the standard "Véhicule ajouté à la réserve ✓" confirmation with no match indication, and the reserve item SHALL remain in `state = 'captured'`.

**Bug 3 — Urgent Flag UX**

2.9 WHEN a boss views a vehicle row in `VesselDetailPage` and the vehicle's status is `enAttente`, THEN the system SHALL display an inline urgent toggle button (flame or alert icon) directly on the list tile so the boss can toggle the urgent flag with a single tap, without opening `VehicleFormSheet`.

2.10 WHEN the boss taps the inline urgent button, THEN the system SHALL call `vehicleRepository.updateVehicle(vin: v.vin, urgent: !v.urgent)` and SHALL provide immediate visual feedback (optimistic UI or loading indicator on the icon) before the server confirms the change.

2.11 WHEN an employee views `SearchPage` and there are urgent-pending vehicles in the result set, THEN the system SHALL display those vehicles in a separate "🚨 Urgents" section pinned at the top of the list, above the normal vessel-grouped list, with a visually distinct banner (e.g., coloured header row).

2.12 WHEN an employee views a vessel's list in `VesselDetailPage` read-only mode and there are urgent-pending vehicles, THEN the system SHALL display those vehicles in a prominent "🚨 Urgents" section at the top of the list, distinct from the rest of the vehicle rows.

### Unchanged Behavior (Regression Prevention)

**Bug 1 — VIN Scanner**

3.1 WHEN Gemini returns a clean 17-character uppercase VIN with no surrounding text, THEN the system SHALL CONTINUE TO detect and populate the VIN field correctly.

3.2 WHEN the user manually types a VIN in the text field, THEN the system SHALL CONTINUE TO accept and validate it without invoking the scan logic.

3.3 WHEN an OCR error occurs (network failure, Gemini exception), THEN the system SHALL CONTINUE TO show the existing error toast and leave the VIN field unchanged.

**Bug 2 — Reserve Auto-Match**

3.4 WHEN a reserve item is added and the VIN does not exist in the `vehicles` table, THEN the system SHALL CONTINUE TO insert the row into `reserve_inspections` with `state = 'captured'` without error.

3.5 WHEN the boss performs a manual import that triggers `match_reserve_on_import` for a batch of VINs, THEN the system SHALL CONTINUE TO match any unmatched reserve items correctly (the auto-match on insert does not interfere with the import-time match).

3.6 WHEN the RPC call for auto-matching fails due to a network error, THEN the system SHALL CONTINUE TO complete the reserve item insert successfully and SHALL inform the employee that the item was saved but auto-match could not be confirmed.

**Bug 3 — Urgent Flag UX**

3.7 WHEN the boss edits a vehicle via `VehicleFormSheet` (long press), THEN the system SHALL CONTINUE TO allow toggling the urgent flag from within the form sheet as before.

3.8 WHEN a vehicle's urgent flag is toggled and its status is NOT `enAttente` (i.e., already found or done), THEN the system SHALL CONTINUE TO display it in the normal list without pinning it to an urgent section.

3.9 WHEN no vehicles in the current list are both urgent and `enAttente`, THEN the system SHALL CONTINUE TO display only the normal list without the "🚨 Urgents" section header.

3.10 WHEN `_sortVehiclesList()` in `SupabaseVehicleRepository` sorts urgent-pending vehicles to the top at the data layer, THEN the system SHALL CONTINUE TO respect that sort order within the urgent section.

---

## Bug Condition Derivation

### Bug 1 — VIN Scanner

```pascal
FUNCTION isBugCondition_Bug1(request)
  INPUT: request with imageBytes, mimeType, geminiResponse
  OUTPUT: boolean

  RETURN (request.maxOutputTokens < 64)
      OR (geminiResponse contains valid VIN but in non-uppercase or with surrounding text)
      OR (strict regex fails AND relaxed parse is not attempted)
      OR (image format != JPEG AND mimeType is hardcoded as 'image/jpeg')
END FUNCTION

// Property: Fix Checking
FOR ALL request WHERE isBugCondition_Bug1(request) DO
  result ← extractVinFromImage'(request)
  ASSERT result IS a valid 17-char VIN OR result = 'NOT_FOUND' with partial feedback
END FOR

// Property: Preservation Checking
FOR ALL request WHERE NOT isBugCondition_Bug1(request) DO
  ASSERT extractVinFromImage(request) = extractVinFromImage'(request)
END FOR
```

### Bug 2 — Reserve Auto-Match

```pascal
FUNCTION isBugCondition_Bug2(reserveInsert)
  INPUT: reserveInsert with vin, companyId
  OUTPUT: boolean

  RETURN match_reserve_on_import RPC is NOT called after insert
END FUNCTION

// Property: Fix Checking
FOR ALL reserveInsert WHERE isBugCondition_Bug2(reserveInsert) DO
  addReserveItem'(reserveInsert)
  ASSERT match_reserve_on_import WAS called with (companyId, [vin])
  IF matched THEN ASSERT employee sees "Correspondance trouvée !" feedback
END FOR

// Property: Preservation Checking
FOR ALL reserveInsert WHERE NOT isBugCondition_Bug2(reserveInsert) DO
  ASSERT addReserveItem(reserveInsert) = addReserveItem'(reserveInsert)
END FOR
```

### Bug 3 — Urgent Flag UX

```pascal
FUNCTION isBugCondition_Bug3(context)
  INPUT: context with viewMode, vehicleList
  OUTPUT: boolean

  RETURN (context.viewMode = 'boss_vessel_detail' AND no inline urgent toggle on row)
      OR (context.viewMode = 'employee_search' AND urgent pending vehicles NOT pinned at top)
      OR (context.viewMode = 'employee_vessel_detail' AND urgent pending vehicles NOT in separate section)
END FUNCTION

// Property: Fix Checking
FOR ALL context WHERE isBugCondition_Bug3(context) DO
  rendered ← buildUI'(context)
  IF context.viewMode = 'boss_vessel_detail'
    THEN ASSERT rendered contains inline urgent button on enAttente rows
  IF context.viewMode IN ['employee_search', 'employee_vessel_detail']
    THEN ASSERT urgent enAttente vehicles appear in pinned "Urgents" section above normal list
END FOR

// Property: Preservation Checking
FOR ALL context WHERE NOT isBugCondition_Bug3(context) DO
  ASSERT buildUI(context) = buildUI'(context)  // non-urgent rows unchanged
END FOR
```
