// Minimal smoke — full FRB runtime is not required for widget tree mount.
// Run: flutter test integration_test/app_smoke_test.dart
// Device: flutter drive --driver=test_driver/integration_test.dart ...

import 'package:aetheros_app/application/application.dart';
import 'package:aetheros_app/application/providers.dart';
import 'package:aetheros_app/application/service_scope.dart';
import 'package:aetheros_app/ui/design/aether_theme.dart';
import 'package:aetheros_app/ui/shell/aether_workbench.dart';
import 'package:aetheros_app/ui/shell/accessibility_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('workbench mounts with stub services', (tester) async {
    final app = AetherApplication(useFrbWorkspace: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [applicationProvider.overrideWithValue(app)],
        child: ServiceScope(
          services: app.services,
          child: AccessibilityHost(
            child: MaterialApp(
              theme: buildAetherTheme(brightness: Brightness.light),
              home: AetherWorkbench(app: app),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(AetherWorkbench), findsOneWidget);
  });
}
