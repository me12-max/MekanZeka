import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aetheros_app/l10n/app_localizations.dart';
import 'package:aetheros_app/ui/design/aether_theme.dart';

void main() {
  testWidgets('light theme tokens expose plan canvas and accent', (tester) async {
    late AetherThemeTokens tokens;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: buildAetherTheme(brightness: Brightness.light),
        home: Builder(
          builder: (context) {
            tokens = AetherThemeTokens.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(tokens.canvas, AetherColorPrimitives.lightCanvas);
    expect(tokens.accent, AetherColorPrimitives.accentLight);
    expect(tokens.textPrimary, AetherColorPrimitives.lightTextPrimary);
  });

  testWidgets('dark theme tokens remain non-light canvas', (tester) async {
    late AetherThemeTokens tokens;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: buildAetherTheme(brightness: Brightness.dark),
        home: Builder(
          builder: (context) {
            tokens = AetherThemeTokens.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(tokens.canvas, isNot(AetherColorPrimitives.lightCanvas));
  });
}
