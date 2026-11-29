import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'home_widget_service.dart';

/// Native widget bridge. Overridden in tests with a fake.
final widgetBridgeProvider = Provider<WidgetBridge>(
  (ref) => const MethodChannelWidgetBridge(),
);

final homeWidgetServiceProvider = Provider<HomeWidgetService>(
  (ref) => HomeWidgetService(ref.watch(widgetBridgeProvider)),
);
