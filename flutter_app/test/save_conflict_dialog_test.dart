import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/editor/editor_document.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/ui/overlays/save_conflict_dialog.dart';

const _conflict = SaveConflict(
  path: 'src/r.txt',
  editorVersion: '1',
  workspaceVersion: 'disk',
);

Future<void> _pump(WidgetTester tester, Widget dialog) => tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Center(child: dialog))),
    );

void main() {
  testWidgets('silinen dosyada yalnızca bilgilendirme gösterilir',
      (tester) async {
    await _pump(
      tester,
      const SaveConflictDialog(
        conflict: _conflict,
        isExternal: true,
        isRemoved: true,
      ),
    );

    expect(find.text('Dosya silindi'), findsOneWidget);
    expect(find.textContaining('src/r.txt'), findsOneWidget);
    expect(find.text('Tamam'), findsOneWidget);
    // Silinmiş dosya için anlamsız seçenekler gösterilmez.
    expect(find.text('Yeniden yükle'), findsNothing);
    expect(find.text('Üzerine yaz'), findsNothing);
  });

  testWidgets('dışarıdan değişen dosyada dört seçenek vardır', (tester) async {
    await _pump(
      tester,
      const SaveConflictDialog(conflict: _conflict, isExternal: true),
    );

    expect(find.text('Dosya dışarıdan değişti'), findsOneWidget);
    for (final label in ['Vazgeç', 'Yerel kalsın', 'Yeniden yükle', 'Üzerine yaz']) {
      expect(find.text(label), findsOneWidget);
    }
  });
}
