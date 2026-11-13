import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aetheros_app/l10n/app_localizations.dart';
import 'package:aetheros_app/ui/shell/mobile_nav_handle.dart';

Widget _host(Widget child) => MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
      home: Scaffold(body: Column(children: [child])),
    );

void main() {
  testWidgets('tutamak dokununca geri çağrıyı tetikler ve etiketi duruma göre değişir',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(_host(
      AetherMobileNavHandle(collapsed: false, onToggle: () => taps++),
    ));
    expect(find.bySemanticsLabel('Hide bottom menu'), findsOneWidget);
    await tester.tap(find.byType(AetherMobileNavHandle));
    expect(taps, 1);

    await tester.pumpWidget(_host(
      AetherMobileNavHandle(collapsed: true, onToggle: () => taps++),
    ));
    expect(find.bySemanticsLabel('Show bottom menu'), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_up_rounded), findsOneWidget);
  });

  testWidgets('AetherCollapsibleNav: tutamak alt menüyü gizler/açar; notifier paylaşılır',
      (tester) async {
    final collapsed = ValueNotifier(false);
    addTearDown(collapsed.dispose);
    await tester.pumpWidget(_host(
      AetherCollapsibleNav(
        collapsed: collapsed,
        child: const SizedBox(key: Key('nav'), height: 56, width: 100),
      ),
    ));
    expect(find.byKey(const Key('nav')), findsOneWidget);

    await tester.tap(find.byType(AetherMobileNavHandle));
    await tester.pumpAndSettle();
    expect(collapsed.value, isTrue);
    expect(find.byKey(const Key('nav')), findsNothing);

    // Komut paleti de aynı notifier'ı değiştirir.
    collapsed.value = false;
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('nav')), findsOneWidget);
  });

  testWidgets('AetherKeyboardAware: klavye kapalıyken keyboardOpen=false',
      (tester) async {
    bool? seen;
    await tester.pumpWidget(_host(
      AetherKeyboardAware(builder: (_, open) {
        seen = open;
        return const SizedBox.shrink();
      }),
    ));
    expect(seen, isFalse);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    expect(seen, isTrue);
  });
}
