import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aetheros_app/l10n/app_localizations.dart';
import 'package:aetheros_app/state/list_query.dart';
import 'package:aetheros_app/state/list_tools.dart';
import 'package:aetheros_app/state/selection.dart';
import 'package:aetheros_app/ui/widgets/aether_bulk_bar.dart';
import 'package:aetheros_app/ui/widgets/aether_list_header.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AetherListHeader', () {
    const filters = [
      ListFilterOption('all', 'Tümü', 4),
      ListFilterOption('failed', 'Hata', 2),
    ];

    Future<ListToolsController> pump(WidgetTester tester) async {
      final tools = ListToolsController(scope: 'w');
      addTearDown(tools.dispose);
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        home: Scaffold(body: AetherListHeader(tools: tools, filters: filters)),
      ));
      return tools;
    }

    testWidgets('çip sayaçlı; dokununca süzgeç değişir', (tester) async {
      final tools = await pump(tester);
      expect(find.text('Tümü (4)'), findsOneWidget);
      await tester.tap(find.text('Hata (2)'));
      await tester.pump();
      expect(tools.query.filter, 'failed');
    });

    testWidgets('arama metni sorguya yansır; temizle düğmesi çalışır',
        (tester) async {
      final tools = await pump(tester);
      await tester.enterText(find.byType(TextField), 'disk');
      await tester.pump();
      expect(tools.query.text, 'disk');
      await tester.tap(find.byTooltip('Aramayı temizle'));
      await tester.pump();
      expect(tools.query.text, '');
    });

    testWidgets('sıralama menüsü', (tester) async {
      final tools = await pump(tester);
      await tester.tap(find.byIcon(Icons.sort));
      await tester.pumpAndSettle();
      await tester.tap(find.text('En eski'));
      await tester.pumpAndSettle();
      expect(tools.query.sort, ListSort.oldest);
    });

    testWidgets('görünümü kaydet, listele, uygula (arama kutusu da güncellenir)',
        (tester) async {
      final tools = await pump(tester);
      tools.setFilter('failed');
      tools.setText('disk');
      await tester.pump();

      await tester.tap(find.byTooltip('Kayıtlı görünümler'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Geçerli görünümü kaydet…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Disk hataları');
      await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
      await tester.pumpAndSettle();
      expect(tools.views.single.name, 'Disk hataları');

      tools.reset();
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');

      await tester.tap(find.byTooltip('Kayıtlı görünümler'));
      await tester.pumpAndSettle();
      expect(find.text('Hata · "disk" · En yeni'), findsOneWidget);
      await tester.tap(find.text('Disk hataları'));
      await tester.pumpAndSettle();
      expect(tools.query.filter, 'failed');
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'disk');
    });
  });

  group('AetherSelectable + AetherBulkBar', () {
    testWidgets('uzun basma seçer; seçim modunda dokunma kartın eylemini '
        'çalıştırmaz, seçimi değiştirir', (tester) async {
      final sel = SelectionController();
      addTearDown(sel.dispose);
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        home: Scaffold(
          body: Column(children: [
            AetherSelectable(
              id: 'a',
              selection: sel,
              child: InkWell(onTap: () => taps++, child: const SizedBox(height: 60, child: Text('A'))),
            ),
            AetherSelectable(
              id: 'b',
              selection: sel,
              child: InkWell(onTap: () => taps++, child: const SizedBox(height: 60, child: Text('B'))),
            ),
          ]),
        ),
      ));

      await tester.tap(find.text('A'));
      expect(taps, 1); // normal modda kartın kendi eylemi

      await tester.longPress(find.text('A'));
      await tester.pump();
      expect(sel.ids, {'a'});

      await tester.tap(find.text('B'));
      await tester.pump();
      expect(taps, 1); // seçim modunda kart eylemi çalışmadı
      expect(sel.ids, {'a', 'b'});

      await tester.tap(find.text('B'));
      await tester.pump();
      expect(sel.ids, {'a'});
    });

    testWidgets('bulk bar: sayaç, Tümü, eylem, kapat', (tester) async {
      final sel = SelectionController();
      addTearDown(sel.dispose);
      var ran = 0;
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        home: Scaffold(
          bottomNavigationBar: AetherBulkBar(
            selection: sel,
            visibleIds: const ['a', 'b', 'c'],
            actions: [
              BulkAction(label: 'İptal (1)', icon: Icons.stop, onPressed: () async => ran++),
              BulkAction(label: 'Pasif', icon: Icons.block, enabled: false, onPressed: () async => ran += 100),
            ],
          ),
        ),
      ));
      expect(find.textContaining('seçili'), findsNothing); // mod kapalı: görünmez

      sel.toggle('a');
      await tester.pump();
      expect(find.text('1 seçili'), findsOneWidget);

      await tester.tap(find.text('Tümü'));
      await tester.pump();
      expect(find.text('3 seçili'), findsOneWidget);
      expect(find.text('Tümü'), findsNothing); // hepsi seçili

      await tester.tap(find.text('İptal (1)'));
      await tester.tap(find.text('Pasif'), warnIfMissed: false);
      expect(ran, 1);

      await tester.tap(find.byTooltip('Seçimi kapat'));
      await tester.pump();
      expect(sel.active, isFalse);
      expect(find.textContaining('seçili'), findsNothing);
    });

    testWidgets('confirmBulk onay/vazgeç', (tester) async {
      bool? result;
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        home: Builder(
          builder: (ctx) => TextButton(
            onPressed: () async => result = await confirmBulk(ctx,
                title: 'Emin misin?', message: 'm', confirmLabel: 'Evet'),
            child: const Text('aç'),
          ),
        ),
      ));
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Evet'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  });
}
