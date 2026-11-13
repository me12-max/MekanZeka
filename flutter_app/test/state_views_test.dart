import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aetheros_app/l10n/app_localizations.dart';
import 'package:aetheros_app/ui/widgets/aether_state_views.dart';
import 'package:aetheros_app/ui/widgets/load_error_banner.dart';

Widget _host(Widget child, {ThemeData? theme}) =>
    MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: theme, home: Scaffold(body: child));

void main() {
  group('AetherEmptyView', () {
    testWidgets('eylem yalnızca etiket ve geri çağrı varsa görünür',
        (tester) async {
      await tester.pumpWidget(_host(const AetherEmptyView(message: 'Boş')));
      expect(find.text('Boş'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);

      var taps = 0;
      await tester.pumpWidget(
        _host(
          AetherEmptyView(
            message: 'Boş',
            actionLabel: 'Ekle',
            onAction: () => taps++,
          ),
        ),
      );
      await tester.tap(find.text('Ekle'));
      expect(taps, 1);
    });
  });

  group('AetherErrorView', () {
    testWidgets('varsayılan başlık ve özel başlık', (tester) async {
      await tester.pumpWidget(_host(const AetherErrorView(message: 'x')));
      expect(find.text('Bir şeyler ters gitti'), findsOneWidget);

      await tester.pumpWidget(
        _host(const AetherErrorView(title: 'Görevler yüklenemedi', message: 'x')),
      );
      expect(find.text('Görevler yüklenemedi'), findsOneWidget);
      expect(find.text('Bir şeyler ters gitti'), findsNothing);
    });

    testWidgets('yeniden dene düğmesi geri çağrıyı tetikler', (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        _host(AetherErrorView(message: 'x', onRetry: () => retries++)),
      );
      await tester.tap(find.text('Yeniden dene'));
      expect(retries, 1);
    });
  });

  testWidgets('AetherLoadingView mesajı gösterir', (tester) async {
    await tester.pumpWidget(
      _host(const AetherLoadingView(message: 'Yükleniyor…')),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Yükleniyor…'), findsOneWidget);
  });

  testWidgets('LoadErrorBanner açık temada sabit koyu zemin kullanmaz',
      (tester) async {
    final banner = LoadErrorBanner();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        
        theme: ThemeData.light(),
        home: Scaffold(
          body: LoadErrorBannerView(banner: banner),
        ),
      ),
    );

    banner.report(Exception('boom'));
    await tester.pump();

    expect(find.text('boom'), findsOneWidget);
    expect(find.text('Yeniden dene'), findsNothing); // no onRetry provided

    final material = tester.widgetList<Material>(find.byType(Material)).where(
          (m) => m.color != null,
        );
    for (final m in material) {
      expect(m.color, isNot(const Color(0xFF2A2415)));
    }

    banner.clear();
    await tester.pumpAndSettle();
    expect(find.text('boom'), findsNothing);
  });
}
