import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/ui/design/mekan_theme.dart';

void main() {
  testWidgets('selected interaction uses accent-tinted background',
      (tester) async {
    late MekanInteractionStyle style;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: ThemeData(brightness: Brightness.light),
        home: Builder(
          builder: (context) {
            style = MekanInteraction.resolveFor(
              context,
              MekanInteractionState.selected,
            );
            return const SizedBox();
          },
        ),
      ),
    );
    expect(style.icon, MekanColorPrimitives.accentLight);
    expect(style.background, isNot(MekanLightSurfaces.sidebar));
  });

  test('legacy resolve remains available without context', () {
    final style = MekanInteraction.resolve(MekanInteractionState.rest);
    expect(style.foreground, MekanTextColors.primary);
  });
}
