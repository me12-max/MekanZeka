import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/ui/views/settings/language_selector.dart';

Widget _host(Locale locale, String value, ValueChanged<String> onChanged) =>
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: LanguageSelector(value: value, onChanged: onChanged),
      ),
    );

void main() {
  testWidgets('İngilizce arayüzde başlık/alt metin İngilizce, seçim bildirilir',
      (tester) async {
    String? picked;
    await tester.pumpWidget(_host(const Locale('en'), 'en', (v) => picked = v));

    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Language of the app interface'), findsOneWidget);
    // Dil adları kendi dilinde yazılır.
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Türkçe'), findsOneWidget);

    await tester.tap(find.text('Türkçe'));
    await tester.pump();
    expect(picked, 'tr');
  });

  testWidgets('Türkçe arayüzde başlık Türkçe; seçili dile yeniden dokunmak yok sayılır',
      (tester) async {
    String? picked;
    await tester.pumpWidget(_host(const Locale('tr'), 'tr', (v) => picked = v));

    expect(find.text('Dil'), findsOneWidget);
    expect(find.text('Uygulama arayüzünün dili'), findsOneWidget);

    // Tek seçimli SegmentedButton'da seçili öğeye tekrar dokunmak değişiklik bildirmez.
    await tester.tap(find.text('Türkçe'));
    await tester.pump();
    expect(picked, isNull);

    await tester.tap(find.text('English'));
    await tester.pump();
    expect(picked, 'en');
  });
}
