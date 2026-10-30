class PvPhotoItem {
  final String id;
  final String url;
  final String label;
  final String? originalKey;

  const PvPhotoItem({
    required this.id,
    required this.url,
    required this.label,
    this.originalKey,
  });
}

class PvPhotoSlotState {
  final String slotKey; // 'km', 'chassis', 'plaque', 'exterior'
  final String label;
  final String subtitle;
  String? selectedPhotoUrl;
  int rotation; // 0, 90, 180, 270

  PvPhotoSlotState({
    required this.slotKey,
    required this.label,
    required this.subtitle,
    this.selectedPhotoUrl,
    this.rotation = 0,
  });

  void rotateClockwise() {
    rotation = (rotation + 90) % 360;
  }

  PvPhotoSlotState copyWith({
    String? selectedPhotoUrl,
    int? rotation,
  }) {
    return PvPhotoSlotState(
      slotKey: slotKey,
      label: label,
      subtitle: subtitle,
      selectedPhotoUrl: selectedPhotoUrl ?? this.selectedPhotoUrl,
      rotation: rotation ?? this.rotation,
    );
  }
}

class PvPhotoPool {
  final List<PvPhotoItem> availablePhotos;
  final Map<String, PvPhotoSlotState> slots;

  PvPhotoPool({
    required this.availablePhotos,
    required this.slots,
  });

  static Map<String, PvPhotoSlotState> defaultSlots({bool isNeuf = false}) {
    return {
      'km': PvPhotoSlotState(
        slotKey: 'km',
        label: isNeuf ? '1. Vue arrière (Neuf)' : '1. Kilométrage compteur',
        subtitle: isNeuf ? 'Photo arrière du véhicule' : 'Compteur kilométrique (ou arrière)',
      ),
      'chassis': PvPhotoSlotState(
        slotKey: 'chassis',
        label: '2. Frappe à froid',
        subtitle: 'Numéro de châssis / VIN gravé',
      ),
      'plaque': PvPhotoSlotState(
        slotKey: 'plaque',
        label: '3. Plaque constructeur',
        subtitle: 'Plaque d\'identification rivetée',
      ),
      'exterior': PvPhotoSlotState(
        slotKey: 'exterior',
        label: '4. Vue d\'ensemble',
        subtitle: 'Vue avant / trois-quarts extérieur',
      ),
    };
  }

  /// Create photo pool from a list of URLs with auto-assignment heuristics
  factory PvPhotoPool.fromUrls(List<String> urls, {bool isNeuf = false}) {
    final items = <PvPhotoItem>[];
    for (int i = 0; i < urls.length; i++) {
      items.add(PvPhotoItem(
        id: 'photo_$i',
        url: urls[i],
        label: 'Photo ${i + 1}',
      ));
    }

    final slots = defaultSlots(isNeuf: isNeuf);

    // Default 1-to-1 sequential assignment if available
    if (urls.isNotEmpty) slots['km']!.selectedPhotoUrl = urls[0];
    if (urls.length > 1) slots['chassis']!.selectedPhotoUrl = urls[1];
    if (urls.length > 2) slots['plaque']!.selectedPhotoUrl = urls[2];
    if (urls.length > 3) slots['exterior']!.selectedPhotoUrl = urls[3];

    return PvPhotoPool(availablePhotos: items, slots: slots);
  }

  /// Create photo pool from a structured JSON photo map (e.g. { 'plaque': '...', 'chassis': '...' })
  factory PvPhotoPool.fromPhotoMap(Map<String, dynamic> photoMap, {bool isNeuf = false}) {
    final items = <PvPhotoItem>[];
    final slots = defaultSlots(isNeuf: isNeuf);

    photoMap.forEach((key, val) {
      if (val is String && val.trim().isNotEmpty) {
        final label = _humanLabelForKey(key);
        items.add(PvPhotoItem(
          id: key,
          url: val.trim(),
          label: label,
          originalKey: key,
        ));
      }
    });

    // Auto-match based on keys
    for (final item in items) {
      final k = (item.originalKey ?? '').toLowerCase();
      if ((k.contains('km') || k.contains('compteur') || k.contains('odometer')) && slots['km']!.selectedPhotoUrl == null) {
        slots['km']!.selectedPhotoUrl = item.url;
      } else if ((k.contains('chassis') || k.contains('vin')) && slots['chassis']!.selectedPhotoUrl == null) {
        slots['chassis']!.selectedPhotoUrl = item.url;
      } else if ((k.contains('plaque') || k.contains('plate')) && slots['plaque']!.selectedPhotoUrl == null) {
        slots['plaque']!.selectedPhotoUrl = item.url;
      } else if ((k.contains('avant') || k.contains('exterior') || k.contains('front')) && slots['exterior']!.selectedPhotoUrl == null) {
        slots['exterior']!.selectedPhotoUrl = item.url;
      } else if (isNeuf && (k.contains('arriere') || k.contains('rear')) && slots['km']!.selectedPhotoUrl == null) {
        slots['km']!.selectedPhotoUrl = item.url;
      }
    }

    // Fill any still-empty slots with unassigned items
    final assignedUrls = slots.values.map((s) => s.selectedPhotoUrl).whereType<String>().toSet();
    final unassigned = items.where((it) => !assignedUrls.contains(it.url)).toList();
    int unassignedIdx = 0;

    for (final slot in slots.values) {
      if (slot.selectedPhotoUrl == null && unassignedIdx < unassigned.length) {
        slot.selectedPhotoUrl = unassigned[unassignedIdx].url;
        unassignedIdx++;
      }
    }

    return PvPhotoPool(availablePhotos: items, slots: slots);
  }

  static String _humanLabelForKey(String key) {
    final k = key.toLowerCase();
    if (k.contains('plaque')) return 'Plaque constructeur';
    if (k.contains('chassis')) return 'Frappe à froid';
    if (k.contains('km') || k.contains('compteur')) return 'Compteur';
    if (k.contains('avant')) return 'Vue avant';
    if (k.contains('arriere')) return 'Vue arrière';
    return key;
  }

  Map<String, Map<String, dynamic>> toPhotosPayload() {
    final payload = <String, Map<String, dynamic>>{};
    slots.forEach((key, slot) {
      if (slot.selectedPhotoUrl != null && slot.selectedPhotoUrl!.isNotEmpty) {
        payload[key] = {
          'url': slot.selectedPhotoUrl,
          'rotation': slot.rotation,
        };
      }
    });
    return payload;
  }
}
