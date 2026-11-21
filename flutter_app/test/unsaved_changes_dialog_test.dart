import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/ui/overlays/unsaved_changes_dialog.dart';

void main() {
  Future<UnsavedChangesAction?> openAndTap(
    WidgetTester tester,
    String label,
  ) async {
    UnsavedChangesAction? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await UnsavedChangesDialog.show(
                    context,
                    fileName: 's.wat',
                  );
                },
                child: const Text('aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('Türkçe metin ve dosya adı gösterir', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        home: Scaffold(body: UnsavedChangesDialog(fileName: 's.wat')),
      ),
    );

    expect(find.text('Kaydedilmemiş değişiklikler'), findsOneWidget);
    expect(find.textContaining('s.wat'), findsOneWidget);
    for (final label in ['Vazgeç', 'Kaydet', 'Kaydetme']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('Kaydet / Kaydetme / Vazgeç doğru sonucu döndürür',
      (tester) async {
    expect(await openAndTap(tester, 'Kaydet'), UnsavedChangesAction.save);
    expect(await openAndTap(tester, 'Kaydetme'), UnsavedChangesAction.discard);
    expect(await openAndTap(tester, 'Vazgeç'), UnsavedChangesAction.cancel);
  });
}
