import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mekanzeka_app/commands/command.dart';
import 'package:mekanzeka_app/commands/command_registry.dart';
import 'package:mekanzeka_app/commands/keymap_controller.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/ui/overlays/keybindings_view.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  CommandRegistry registry() => CommandRegistry()
    ..registerAll([
      Command(id: 'editor.save', title: 'Kaydet', category: 'File', handler: (_) async {}),
      Command(id: 'editor.closeTab', title: 'Sekmeyi kapat', category: 'File', handler: (_) async {}),
    ]);

  Future<KeymapController> pump(WidgetTester tester) async {
    final keys = KeymapController();
    await tester.pumpWidget(MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
      home: KeybindingsView(registry: registry(), keys: keys),
    ));
    return keys;
  }

  testWidgets('komutlar ve varsayılan kısayolları listelenir', (tester) async {
    await pump(tester);
    expect(find.text('Kaydet'), findsOneWidget);
    expect(find.text('Ctrl+S'), findsOneWidget);
    expect(find.text('Ctrl+W'), findsOneWidget);
  });

  testWidgets('arama komutu süzer', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField).first, 'sekme');
    await tester.pump();
    expect(find.text('Kaydet'), findsNothing);
    expect(find.text('Sekmeyi kapat'), findsOneWidget);
  });

  testWidgets('metinle yeni kısayol atanır ve listede görünür', (tester) async {
    final keys = await pump(tester);
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ctrl+alt+k');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
    await tester.pumpAndSettle();
    expect(keys.keymap.chordsFor('editor.save'), ['ctrl+alt+k']);
    expect(find.text('Ctrl+Alt+K'), findsOneWidget);
    expect(find.text('Tümünü sıfırla'), findsOneWidget);
  });

  testWidgets('güvensiz kombinasyonda Kaydet kapalıdır', (tester) async {
    final keys = await pump(tester);
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'k');
    await tester.pump();
    final save = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'));
    expect(save.onPressed, isNull);
    expect(keys.keymap.chordsFor('editor.save'), ['ctrl+s']);
  });

  testWidgets('çakışma uyarısı gösterilir; kaydedince diğer komuttan alınır',
      (tester) async {
    final keys = await pump(tester);
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ctrl+w');
    await tester.pump();
    expect(find.textContaining('Sekmeyi kapat'), findsWidgets);
    expect(find.textContaining('ondan alınır'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
    await tester.pumpAndSettle();
    expect(keys.keymap.chordsFor('editor.save'), ['ctrl+w']);
    expect(keys.keymap.chordsFor('editor.closeTab'), isEmpty);
    expect(keys.keymap.conflicts, isEmpty);
  });

  testWidgets('Kaldır atamayı siler, Varsayılan geri getirir', (tester) async {
    final keys = await pump(tester);
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaldır'));
    await tester.pumpAndSettle();
    expect(keys.keymap.chordsFor('editor.save'), isEmpty);
    expect(find.text('Atanmamış'), findsOneWidget);

    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Varsayılan'));
    await tester.pumpAndSettle();
    expect(keys.keymap.chordsFor('editor.save'), ['ctrl+s']);
  });
}
