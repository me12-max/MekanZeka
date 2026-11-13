import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart' show CodeEditorTapRegion;

import 'package:aetheros_app/commands/mobile_chords.dart';
import 'package:aetheros_app/editor/editor_actions.dart';
import 'package:aetheros_app/editor/editor_controller.dart';
import 'package:aetheros_app/editor/editor_document.dart';
import 'package:aetheros_app/l10n/app_localizations.dart';
import 'package:aetheros_app/ui/shell/editor_accessory_host.dart';
import 'package:aetheros_app/ui/widgets/editor_accessory_bar.dart';

void main() {
  void wide(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Widget host(Widget child) =>
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Column(children: [child])));

  testWidgets('sembol ekler, Tab girinti eylemi gönderir', (tester) async {
    wide(tester);
    final inserted = <String>[];
    final actions = <EditorAction>[];
    await tester.pumpWidget(host(AetherEditorAccessoryBar(
      onInsert: inserted.add,
      onAction: actions.add,
      onChord: (_) {},
    )));

    await tester.tap(find.text('{'));
    await tester.tap(find.text('Tab'));
    await tester.tap(find.byIcon(Icons.keyboard_hide_outlined));
    expect(inserted, ['{']);
    expect(actions, [EditorAction.indent, EditorAction.hideKeyboard]);
  });

  testWidgets('Ctrl kurulunca eylem satırı çıkar; seçilince tek seferlik söner',
      (tester) async {
    wide(tester);
    final chords = <MobileChord>[];
    await tester.pumpWidget(host(AetherEditorAccessoryBar(
      onInsert: (_) {},
      onAction: (_) {},
      onChord: chords.add,
    )));

    expect(find.text('Kaydet'), findsNothing);
    await tester.tap(find.text('Ctrl'));
    await tester.pump();
    expect(find.text('Kaydet'), findsOneWidget);
    expect(find.text('{'), findsNothing, reason: 'semboller gizlenir');

    await tester.tap(find.text('Kaydet'));
    await tester.pump();
    expect(chords.single.commandId, 'editor.save');
    expect(find.text('Kaydet'), findsNothing);
    expect(find.text('{'), findsOneWidget, reason: 'tek seferlik: söndü');
  });

  testWidgets('aynı değiştiriciye tekrar dokunmak kapatır; Fn grubu ayrıdır',
      (tester) async {
    wide(tester);
    await tester.pumpWidget(host(AetherEditorAccessoryBar(
      onInsert: (_) {},
      onAction: (_) {},
      onChord: (_) {},
    )));
    await tester.tap(find.text('Alt'));
    await tester.pump();
    expect(find.text('Satır kaydır'), findsOneWidget);
    await tester.tap(find.text('Alt'));
    await tester.pump();
    expect(find.text('Satır kaydır'), findsNothing);

    await tester.tap(find.text('Fn'));
    await tester.pump();
    expect(find.text('Tanıma git'), findsOneWidget);
  });

  testWidgets('host: yalnızca klavye açık VE odak editörde iken çubuk görünür',
      (tester) async {
    wide(tester);
    final c = EditorController(EditorDocument(path: 'a.txt', content: ''));
    final cmds = <String>[];
    final actions = <EditorAction>[];
    c.actionHook = (a) {
      actions.add(a);
      return true;
    };
    await tester.pumpWidget(MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
      home: Scaffold(
        body: AetherEditorAccessoryHost(
          resolveController: () => c,
          onRunCommand: cmds.add,
          child: const Center(child: TextField(key: Key('field'))),
        ),
      ),
    ));
    expect(find.byType(AetherEditorAccessoryBar), findsNothing);

    // Klavye açık ama odak yok → görünmez.
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    expect(find.byType(AetherEditorAccessoryBar), findsNothing);

    // Odak editör alanına gelince görünür.
    await tester.tap(find.byKey(const Key('field')));
    await tester.pump();
    expect(find.byType(AetherEditorAccessoryBar), findsOneWidget);

    // Eylem etkin denetleyiciye, komut kayda gider.
    await tester.tap(find.byIcon(Icons.undo));
    expect(actions, [EditorAction.undo]);
    await tester.tap(find.text('Ctrl'));
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    expect(cmds, ['editor.save']);

    // Klavye kapanınca çubuk gider.
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    expect(find.byType(AetherEditorAccessoryBar), findsNothing);
  });

  testWidgets('çubuk editörün parçası sayılır: dokunuş odağı düşürmez', (tester) async {
    // re_editor, CodeEditorTapRegion dışındaki dokunuşta odağı bırakır.
    await tester.pumpWidget(MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
      home: Scaffold(
        body: AetherEditorAccessoryBar(
          onInsert: (_) {},
          onAction: (_) {},
          onChord: (_) {},
        ),
      ),
    ));
    expect(find.byType(CodeEditorTapRegion), findsOneWidget);
  });
}
