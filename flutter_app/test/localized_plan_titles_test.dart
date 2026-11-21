import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/l10n/app_localizations_en.dart';
import 'package:mekanzeka_app/l10n/app_localizations_tr.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;
import 'package:mekanzeka_app/ui/localized_labels.dart';
import 'package:mekanzeka_app/ui/views/audit/audit_view.dart';

void main() {
  final en = AppLocalizationsEn();
  final tr = AppLocalizationsTr();

  group('localizedTaskTitle', () {
    const builtins = {
      'Cevap hazırlandı': ('Cevap hazırlandı', 'Answer ready'),
      'Görev başarısız': ('Görev başarısız', 'Task failed'),
      'Görev iptal edildi': ('Görev iptal edildi', 'Task cancelled'),
      'Plan hazırlanıyor': ('Plan hazırlanıyor', 'Preparing the plan'),
      'Sonraki adım planlanıyor':
          ('Sonraki adım planlanıyor', 'Planning the next step'),
    };

    test('yerleşik başlıklar iki dilde çevrilir', () {
      builtins.forEach((source, expected) {
        expect(localizedTaskTitle(source, tr), expected.$1, reason: source);
        expect(localizedTaskTitle(source, en), expected.$2, reason: source);
      });
    });

    test('"— onay bekliyor" soneki çevrilir, adım adı korunur', () {
      const title = 'Dosya yaz: a.txt — onay bekliyor';
      expect(localizedTaskTitle(title, tr), title);
      expect(
        localizedTaskTitle(title, en),
        'Dosya yaz: a.txt — awaiting approval',
      );
    });

    test('dinamik (araç) başlıkları olduğu gibi kalır', () {
      expect(localizedTaskTitle('Plan', en), 'Plan');
      expect(localizedTaskTitle('Execute tools', tr), 'Execute tools');
    });
  });

  group('localizedActivitySummary', () {
    test('yedek "Onay bekliyor: araç" metni çevrilir', () {
      expect(localizedActivitySummary('Onay bekliyor: terminal', tr),
          'Onay bekliyor: terminal');
      expect(localizedActivitySummary('Onay bekliyor: terminal', en),
          'Awaiting approval: terminal');
    });

    test('sunucudan gelen özetler değişmez', () {
      expect(localizedActivitySummary('ls -la çalıştırıldı', en),
          'ls -la çalıştırıldı');
    });
  });

  group('describeAnchor + l10n', () {
    test('l10n verilmezse eski Türkçe metin korunur', () {
      final d = describeAnchor(const rust.AuditAnchorCheck(state: 'invalid'));
      expect(d.title, 'Geçersiz çıpa');
    });

    test('geçersiz biçim iki dilde', () {
      const c = rust.AuditAnchorCheck(state: 'invalid');
      expect(describeAnchor(c, tr).title, 'Geçersiz çıpa');
      expect(describeAnchor(c, en).title, 'Invalid anchor');
      expect(describeAnchor(c, en).detail, contains('64-character'));
    });

    test('bulundu ve sağlam: konum ve olay sayısı yerleşir', () {
      const c = rust.AuditAnchorCheck(
        state: 'found',
        position: 2,
        eventsAfter: 7,
        chainOk: true,
      );
      expect(describeAnchor(c, en).title, 'Anchor verified');
      expect(describeAnchor(c, en).detail, contains('record #3'));
      expect(describeAnchor(c, en).detail, contains('7 events were added'));
      // Türkçe, eski (l10n'siz) metinle birebir aynıdır.
      expect(describeAnchor(c, tr).detail, describeAnchor(c).detail);
    });

    test('bulundu ama bozuk: konum yerleşir', () {
      const c = rust.AuditAnchorCheck(
        state: 'found',
        position: 0,
        eventsAfter: 1,
        chainOk: false,
      );
      expect(describeAnchor(c, en).title, 'Anchor found but the chain is broken');
      expect(describeAnchor(c, en).detail, contains('record #1'));
      expect(describeAnchor(c, tr).detail, describeAnchor(c).detail);
    });

    test('bulunamadı: pencere ve en eski kayıt yerleşir', () {
      const c = rust.AuditAnchorCheck(
        state: 'not_found',
        windowEvents: 42,
        oldestCreatedAt: 1700000000000,
      );
      final d = describeAnchor(c, en);
      expect(d.title, 'Anchor not in the chain');
      expect(d.detail, contains('42-record window'));
      expect(d.detail, contains('(oldest record: '));
      expect(describeAnchor(c, tr).detail, describeAnchor(c).detail);
    });

    test('en eski kayıt yoksa ek metin gelmez', () {
      const c = rust.AuditAnchorCheck(state: 'not_found', windowEvents: 5);
      expect(describeAnchor(c, en).detail, isNot(contains('oldest record')));
    });
  });
}
