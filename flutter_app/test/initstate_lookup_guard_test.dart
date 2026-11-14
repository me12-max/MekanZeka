import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regresyon koruması: `initState` gövdesinde `dependOnInheritedWidget…`
/// çağrısı yapılamaz. Flutter debug'da "called before initState() completed"
/// hatası verir; release'te kontrol kalktığı için APK'da fark edilmez ama
/// debug/test ortamında ekran bozulur. `ServiceScope.of/maybeOf` (abonelikli)
/// yerine `ServiceScope.read` kullanın ya da çağrıyı post-frame'e erteleyin.
void main() {
  test('initState içinde abonelikli InheritedWidget araması yok', () {
    final offenders = <String>[];
    final lookup = RegExp(
      r'ServiceScope\.(of|maybeOf)\(|Theme\.of\(|MediaQuery\.of\(|Localizations\.of\(|context\.l10n',
    );
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final src = entity.readAsStringSync();
      for (final m in RegExp(r'void initState\(\)\s*\{').allMatches(src)) {
        var depth = 1;
        var i = m.end;
        while (i < src.length && depth > 0) {
          final c = src[i];
          if (c == '{') depth++;
          if (c == '}') depth--;
          i++;
        }
        final body = src.substring(m.end, i);
        if (lookup.hasMatch(body)) offenders.add(entity.path);
      }
    }
    expect(offenders, isEmpty,
        reason: 'initState içinde abonelikli arama: ${offenders.join(', ')}');
  });
}
