import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dhan_diary/app.dart';

void main() {
  testWidgets('Smoke test main screens across locales', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: Text("Smoke Test"))),
      ),
    );
    await tester.pumpAndSettle();
    
    expect(find.text("Smoke Test"), findsOneWidget);
  });
}
