import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Index of the selected bottom-navigation tab. Shared so any screen
/// (e.g. Home "See all") can navigate to another tab.
class TabIndexController extends Notifier<int> {
  @override
  int build() => 0;

  void goTo(int index) => state = index;
}

final tabIndexProvider =
    NotifierProvider<TabIndexController, int>(TabIndexController.new);
