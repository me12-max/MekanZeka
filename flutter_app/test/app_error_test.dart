import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:aetheros_app/core/app_error.dart';
import 'package:aetheros_app/core/app_log.dart';
import 'package:aetheros_app/l10n/app_localizations_en.dart';
import 'package:aetheros_app/l10n/app_localizations_tr.dart';

/// `toString()` boş dönen bir hata (genel mesaja düşmeyi sınamak için).
class _Silent implements Exception {
  @override
  String toString() => '';
}

void main() {
  final en = AppLocalizationsEn();
  final tr = AppLocalizationsTr();

  group('userFacingError', () {
    test('AetherAppException mesajı olduğu gibi döner', () {
      expect(userFacingError(const AetherNetworkException('Ağ yok')), 'Ağ yok');
      expect(userFacingError(const AetherValidationException('Geçersiz')),
          'Geçersiz');
      expect(userFacingError(const AetherBackendException('Sunucu')), 'Sunucu');
    });

    test('zaman aşımı: yedek metin ve iki dil', () {
      final e = TimeoutException('t');
      expect(userFacingError(e),
          'İşlem zaman aşımına uğradı. Lütfen tekrar dene.');
      expect(userFacingError(e, tr), tr.errorTimeout);
      expect(userFacingError(e, en), en.errorTimeout);
    });

    test('bozuk biçim: yedek metin ve iki dil', () {
      const e = FormatException('x');
      expect(userFacingError(e), 'Sunucudan beklenmeyen veri alındı.');
      expect(userFacingError(e, tr), tr.errorBadFormat);
      expect(userFacingError(e, en), en.errorBadFormat);
    });

    test("'Exception: ' öneki atılır, mesaj korunur", () {
      expect(userFacingError(Exception('disk dolu')), 'disk dolu');
    });

    test('boş mesaj genel hataya düşer', () {
      expect(userFacingError(_Silent()), 'Beklenmeyen bir hata oluştu.');
      expect(userFacingError(_Silent(), en), en.errorGeneric);
    });

    test('Android izin/spawn hatası anlaşılır metne çevrilir', () {
      final e = Exception('Permission denied (os error 13) while spawn');
      expect(userFacingError(e, tr), tr.errorPermissionSpawn);
      expect(userFacingError(e, en), en.errorPermissionSpawn);
    });

    test('çok uzun mesaj 240 karaktere kırpılır', () {
      final msg = userFacingError(Exception('x' * 500));
      expect(msg.length, 240);
      expect(msg.endsWith('...'), isTrue);
    });
  });

  group('reportError', () {
    late AppLogSink previous;
    late MemoryLogSink memory;

    setUp(() {
      previous = AppLog.sink;
      memory = MemoryLogSink(capacity: 10);
      AppLog.sink = memory;
    });
    tearDown(() => AppLog.sink = previous);

    test('kullanıcı metnini döner, ayrıntıyı uyarı olarak günlüğe yazar', () {
      final stack = StackTrace.current;
      final err = Exception('disk dolu');

      final msg = reportError(err, stack, where: 'Kaydet');

      expect(msg, 'disk dolu');
      expect(memory.events, hasLength(1));
      final event = memory.events.single;
      expect(event.level, LogLevel.warn);
      expect(event.message, contains('Kaydet'));
      expect(event.error, same(err));
      expect(event.stackTrace, same(stack));
    });

    test('l10n verilirse yerelleştirilmiş metin döner', () {
      final msg =
          reportError(TimeoutException('t'), null, where: 'Ara', l10n: en);
      expect(msg, en.errorTimeout);
      expect(memory.events.single.stackTrace, isNull);
    });
  });
}
