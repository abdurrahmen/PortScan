import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Navigation state for the Employee Shell
class EmployeeNavState {
  final int tabIndex;
  final int? searchFilterIndex; // Pre-filter for SearchPage
  final String? vesselFilterId; // Filter SearchPage to a specific vessel

  EmployeeNavState({
    required this.tabIndex,
    this.searchFilterIndex,
    this.vesselFilterId,
  });

  EmployeeNavState copyWith({
    int? tabIndex,
    int? searchFilterIndex,
    String? vesselFilterId,
  }) {
    return EmployeeNavState(
      tabIndex: tabIndex ?? this.tabIndex,
      searchFilterIndex: searchFilterIndex ?? this.searchFilterIndex,
      vesselFilterId: vesselFilterId ?? this.vesselFilterId,
    );
  }
}

class EmployeeNavNotifier extends StateNotifier<EmployeeNavState> {
  EmployeeNavNotifier() : super(EmployeeNavState(tabIndex: 0));

  void selectTab(int index, {int? searchFilterIndex, String? vesselFilterId}) {
    state = EmployeeNavState(
      tabIndex: index,
      searchFilterIndex: searchFilterIndex,
      vesselFilterId: vesselFilterId,
    );
  }

  void clearSearchFilter() {
    state = EmployeeNavState(tabIndex: state.tabIndex);
  }
}

final employeeNavProvider = StateNotifierProvider<EmployeeNavNotifier, EmployeeNavState>((ref) {
  return EmployeeNavNotifier();
});
