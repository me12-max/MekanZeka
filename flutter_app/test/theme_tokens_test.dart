import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/ui/design/mekan_theme.dart';

void main() {
  testWidgets('light theme tokens expose plan canvas and accent', (tester) async {
    late MekanThemeTokens tokens;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: buildMekanTheme(brightness: Brightness.light),
        home: Builder(
          builder: (context) {
            tokens = MekanThemeTokens.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(tokens.canvas, MekanColorPrimitives.lightCanvas);
    expect(tokens.accent, MekanColorPrimitives.accentLight);
    expect(tokens.textPrimary, MekanColorPrimitives.lightTextPrimary);
  });

  testWidgets('dark theme tokens remain non-light canvas', (tester) async {
    late MekanThemeTokens tokens;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: buildMekanTheme(brightness: Brightness.dark),
        home: Builder(
          builder: (context) {
            tokens = MekanThemeTokens.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(tokens.canvas, isNot(MekanColorPrimitives.lightCanvas));
  });
}
