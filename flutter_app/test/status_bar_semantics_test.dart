import 'package:aetheros_app/l10n/app_localizations.dart';
import 'package:aetheros_app/state/app_state.dart';
import 'package:aetheros_app/state/problems_state.dart';
import 'package:aetheros_app/ui/design/aether_theme.dart';
import 'package:aetheros_app/ui/shell/status_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('status bar exposes semantics label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: buildAetherTheme(brightness: Brightness.light),
        home: const Scaffold(
          body: AetherStatusBar(state: AppState()),
        ),
      ),
    );
    final semantics = tester.getSemantics(find.byType(AetherStatusBar));
    expect(semantics.label, contains('Status bar'));
  });

  testWidgets('hata sayacına dokunmak onProblemsTap çağırır', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: buildAetherTheme(brightness: Brightness.light),
        home: Scaffold(
          body: AetherStatusBar(
            state: const AppState(
              problems: ProblemsState(items: [
                ProblemItem(
                  id: '1',
                  message: 'x',
                  severity: ProblemSeverity.error,
                  path: 'a.rs',
                  line: 1,
                ),
              ]),
            ),
            onProblemsTap: () => taps++,
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(AetherIcons.error));
    expect(taps, 1);
  });
}
