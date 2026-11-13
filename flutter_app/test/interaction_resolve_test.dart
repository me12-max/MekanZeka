import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aetheros_app/l10n/app_localizations.dart';
import 'package:aetheros_app/ui/design/aether_theme.dart';

void main() {
  testWidgets('selected interaction uses accent-tinted background',
      (tester) async {
    late AetherInteractionStyle style;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: ThemeData(brightness: Brightness.light),
        home: Builder(
          builder: (context) {
            style = AetherInteraction.resolveFor(
              context,
              AetherInteractionState.selected,
            );
            return const SizedBox();
          },
        ),
      ),
    );
    expect(style.icon, AetherColorPrimitives.accentLight);
    expect(style.background, isNot(AetherLightSurfaces.sidebar));
  });

  test('legacy resolve remains available without context', () {
    final style = AetherInteraction.resolve(AetherInteractionState.rest);
    expect(style.foreground, AetherTextColors.primary);
  });
}
