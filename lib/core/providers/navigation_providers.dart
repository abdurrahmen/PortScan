import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Navigation state for the Employee Shell
class EmployeeNavState {
  final int tabIndex;
  final int? searchFilterIndex; // Pre-filter for SearchPage
  final String? vesselFilterId; // Filter SearchPage to a specific vessel
  final String? searchQuery; // Search query to pre-fill on SearchPage

  EmployeeNavState({
    required this.tabIndex,
    this.searchFilterIndex,
    this.vesselFilterId,
    this.searchQuery,
  });

  EmployeeNavState copyWith({
    int? tabIndex,
    int? searchFilterIndex,
    String? vesselFilterId,
    String? searchQuery,
  }) {
    return EmployeeNavState(
      tabIndex: tabIndex ?? this.tabIndex,
      searchFilterIndex: searchFilterIndex ?? this.searchFilterIndex,
      vesselFilterId: vesselFilterId ?? this.vesselFilterId,
      searchQuery: searchQuery ?? this.searchQuery,
    );
  }
}

class EmployeeNavNotifier extends StateNotifier<EmployeeNavState> {
  EmployeeNavNotifier() : super(EmployeeNavState(tabIndex: 0));

  void selectTab(int index, {int? searchFilterIndex, String? vesselFilterId, String? searchQuery}) {
    state = EmployeeNavState(
      tabIndex: index,
      searchFilterIndex: searchFilterIndex,
      vesselFilterId: vesselFilterId,
      searchQuery: searchQuery,
    );
  }

  void clearSearchFilter() {
    state = EmployeeNavState(tabIndex: state.tabIndex);
  }
}

final employeeNavProvider = StateNotifierProvider<EmployeeNavNotifier, EmployeeNavState>((ref) {
  return EmployeeNavNotifier();
});

/// Navigation state for the Boss Shell
class BossNavState {
  final int tabIndex;
  BossNavState({required this.tabIndex});
}

class BossNavNotifier extends StateNotifier<BossNavState> {
  BossNavNotifier() : super(BossNavState(tabIndex: 0));

  void selectTab(int index) {
    state = BossNavState(tabIndex: index);
  }
}

final bossNavProvider = StateNotifierProvider<BossNavNotifier, BossNavState>((ref) {
  return BossNavNotifier();
});

