import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/l10n/app_localizations.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;
import 'package:mekanzeka_app/ui/views/audit/audit_view.dart';

rust.AuditEvent _ev(String id, String kind, String summary, int ms) =>
    rust.AuditEvent(
      id: id,
      agentId: 'agent',
      executionId: 'exec',
      kindLabel: kind,
      summary: summary,
      detailsJson: '{"k":1}',
      hash: 'abcdef0123456789abcdef',
      createdAt: ms,
    );

Widget _host(AuditView view) => MaterialApp(
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: view),
    );

void main() {
  group('describeChain', () {
    test('sağlam zincir', () {
      final d = describeChain(const rust.AuditChainStatus(
        ok: true,
        verified: 5,
        legacy: 0,
        headHash: 'x',
      ));
      expect(d.ok, isTrue);
      expect(d.title, 'Bütünlük doğrulandı');
      expect(d.detail, '5 kayıt zincirli');
    });

    test('eski kayıtlar bildirilir', () {
      final d = describeChain(const rust.AuditChainStatus(
        ok: true,
        verified: 2,
        legacy: 3,
        headHash: 'x',
      ));
      expect(d.detail, contains('3 eski kayıt doğrulanamaz'));
    });

    test('yalnızca eski kayıt varsa doğrulandı denmez', () {
      final d = describeChain(const rust.AuditChainStatus(
        ok: true,
        verified: 0,
        legacy: 4,
        headHash: '',
      ));
      expect(d.title, 'Kayıtlar eski biçimde');
      expect(d.title, isNot('Bütünlük doğrulandı'));
    });

    test('bozuk zincir sırayı ve olayı söyler', () {
      final d = describeChain(const rust.AuditChainStatus(
        ok: false,
        verified: 1,
        legacy: 0,
        brokenEventId: '12345678-aaaa-bbbb',
        brokenIndex: 1,
        headHash: 'x',
      ));
      expect(d.ok, isFalse);
      expect(d.title, 'Zincir bozuk');
      expect(d.detail, contains('2. sırada'));
      expect(d.detail, contains('olay 12345678'));
    });
  });

  testWidgets('olaylar yeniden eskiye sıralanır ve bütünlük gösterilir',
      (tester) async {
    await tester.pumpWidget(_host(AuditView(
      loadEvents: () async => [
        _ev('1', 'tool_invoked', 'ilk olay', 1000),
        _ev('2', 'execution_summary', 'son olay', 2000),
      ],
      verifyChain: () async => const rust.AuditChainStatus(
        ok: true,
        verified: 2,
        legacy: 0,
        headHash: 'abcdef0123456789abcdef',
      ),
      verifyAnchor: (_) async => const rust.AuditAnchorCheck(state: 'not_found'),
    )));
    await tester.pumpAndSettle();

    expect(find.text('Bütünlük doğrulandı'), findsOneWidget);
    expect(find.textContaining('abcdef012345'), findsOneWidget);
    final newer = tester.getTopLeft(find.text('son olay')).dy;
    final older = tester.getTopLeft(find.text('ilk olay')).dy;
    expect(newer, lessThan(older), reason: 'en yeni en üstte');
  });

  testWidgets('bozuk zincir uyarı gösterir', (tester) async {
    await tester.pumpWidget(_host(AuditView(
      loadEvents: () async => [_ev('1', 'tool_invoked', 'olay', 1000)],
      verifyChain: () async => const rust.AuditChainStatus(
        ok: false,
        verified: 0,
        legacy: 0,
        brokenEventId: 'deadbeef-0000',
        brokenIndex: 0,
        headHash: 'x',
      ),
      verifyAnchor: (_) async => const rust.AuditAnchorCheck(state: 'not_found'),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Zincir bozuk'), findsOneWidget);
    expect(find.text('Bütünlük doğrulandı'), findsNothing);
  });

  testWidgets('kayıt yoksa boş durum', (tester) async {
    await tester.pumpWidget(_host(AuditView(
      loadEvents: () async => const [],
      verifyChain: () async => const rust.AuditChainStatus(
        ok: true,
        verified: 0,
        legacy: 0,
        headHash: '',
      ),
      verifyAnchor: (_) async => const rust.AuditAnchorCheck(state: 'not_found'),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Henüz denetim kaydı yok'), findsOneWidget);
  });

  testWidgets('yükleme hatasında yeniden dene gösterilir', (tester) async {
    await tester.pumpWidget(_host(AuditView(
      loadEvents: () async => throw StateError('runtime hazır değil'),
      verifyChain: () async => throw StateError('kullanılmaz'),
      verifyAnchor: (_) async => const rust.AuditAnchorCheck(state: 'not_found'),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Denetim kayıtları yüklenemedi'), findsOneWidget);
    expect(find.text('Yeniden dene'), findsOneWidget);
  });

  group('describeAnchor', () {
    test('geçersiz biçim', () {
      final d = describeAnchor(const rust.AuditAnchorCheck(state: 'invalid'));
      expect(d.title, 'Geçersiz çıpa');
      expect(d.tone, AuditTone.warn);
    });

    test('bulundu ve zincir sağlam', () {
      final d = describeAnchor(const rust.AuditAnchorCheck(
        state: 'found',
        position: 2,
        eventsAfter: 7,
        chainOk: true,
      ));
      expect(d.tone, AuditTone.ok);
      expect(d.title, 'Çıpa doğrulandı');
      expect(d.detail, contains('3. kayıt'));
      expect(d.detail, contains('7 olay eklendi'));
    });

    test('bulundu ama zincir bozuk iyi haber vermez', () {
      final d = describeAnchor(const rust.AuditAnchorCheck(
        state: 'found',
        position: 0,
        eventsAfter: 1,
        chainOk: false,
      ));
      expect(d.tone, AuditTone.bad);
      expect(d.title, isNot('Çıpa doğrulandı'));
    });

    test('bulunamadı: iki olası nedeni dürüstçe söyler', () {
      final d = describeAnchor(const rust.AuditAnchorCheck(
        state: 'not_found',
        windowEvents: 42,
        oldestCreatedAt: 1700000000000,
      ));
      expect(d.title, 'Çıpa zincirde yok');
      expect(d.detail, contains('42 kayıtlık pencere'));
      expect(d.detail, contains('ayırt edilemez'));
      expect(d.detail, contains('silinmiş'));
      expect(d.detail, contains('en eski kayıt'));
    });
  });

  testWidgets('çıpa doğrulama penceresi sonucu gösterir', (tester) async {
    String? asked;
    await tester.pumpWidget(_host(AuditView(
      loadEvents: () async => [_ev('1', 'tool_invoked', 'olay', 1000)],
      verifyChain: () async => const rust.AuditChainStatus(
        ok: true,
        verified: 1,
        legacy: 0,
        headHash: 'abcdef0123456789abcdef',
      ),
      verifyAnchor: (a) async {
        asked = a;
        return const rust.AuditAnchorCheck(
          state: 'found',
          position: 0,
          eventsAfter: 3,
          chainOk: true,
        );
      },
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Çıpa doğrula'));
    await tester.pumpAndSettle();

    // Hash girilmeden "Doğrula" kapalı.
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Doğrula')).onPressed,
      isNull,
    );

    await tester.enterText(find.byType(TextField), '  AbCd1234  ');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Doğrula'));
    await tester.pumpAndSettle();

    expect(
      asked,
      '  AbCd1234  ',
      reason: 'olduğu gibi gönderilir; Rust temizler',
    );
    expect(find.text('Çıpa doğrulandı'), findsOneWidget);
    expect(find.textContaining('3 olay eklendi'), findsOneWidget);
  });
}
