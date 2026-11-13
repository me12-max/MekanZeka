import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ARB (kaynak) ile üretilen Dart dosyaları arasındaki sapmayı yakalar.
/// Üretici: `python3 tool/l10n_gen.py` (CI'da `--check` ile de doğrulanır).
Map<String, dynamic> _arb(String locale) =>
    jsonDecode(File('lib/l10n/app_$locale.arb').readAsStringSync())
        as Map<String, dynamic>;

Set<String> _keys(Map<String, dynamic> arb) =>
    arb.keys.where((k) => !k.startsWith('@')).toSet();

Set<String> _placeholders(String value) =>
    RegExp(r'\{(\w+)\}').allMatches(value).map((m) => m.group(1)!).toSet();

void main() {
  final en = _arb('en');
  final tr = _arb('tr');

  test('en ve tr aynı anahtarlara sahiptir', () {
    expect(_keys(en).difference(_keys(tr)), isEmpty,
        reason: 'tr\'de eksik anahtarlar');
    expect(_keys(tr).difference(_keys(en)), isEmpty,
        reason: 'en\'de eksik anahtarlar');
  });

  test('hiçbir çeviri boş değildir', () {
    for (final arb in [en, tr]) {
      for (final k in _keys(arb)) {
        expect((arb[k] as String).trim(), isNotEmpty, reason: k);
      }
    }
  });

  test('yer tutucular iki dilde aynıdır ve en\'de tipleri tanımlıdır', () {
    for (final k in _keys(en)) {
      final a = _placeholders(en[k] as String);
      final b = _placeholders(tr[k] as String);
      expect(b, a, reason: '$k: yer tutucu kümesi dillerde farklı');
      if (a.isEmpty) continue;
      final meta = en['@$k'] as Map<String, dynamic>?;
      expect(meta, isNotNull, reason: '$k: @$k meta eksik');
      final defs = (meta!['placeholders'] as Map<String, dynamic>).keys.toSet();
      expect(defs, a, reason: '$k: placeholders tanımı metinle uyuşmuyor');
      for (final p in a) {
        final type =
            ((meta['placeholders'] as Map)[p] as Map)['type'] as String?;
        expect(['String', 'int', 'num', 'double'], contains(type),
            reason: '$k.$p: desteklenmeyen tip');
      }
    }
  });

  test('üretilen Dart dosyaları ARB ile senkron', () {
    final member = RegExp(r'^\s+String (?:get )?(\w+)\b', multiLine: true);
    for (final file in [
      'app_localizations.dart',
      'app_localizations_en.dart',
      'app_localizations_tr.dart',
    ]) {
      final text = File('lib/l10n/$file').readAsStringSync();
      final members = member.allMatches(text).map((m) => m.group(1)!).toSet();
      expect(_keys(en).difference(members), isEmpty,
          reason: '$file: ARB\'de olup Dart\'ta olmayan anahtarlar '
              '(python3 tool/l10n_gen.py çalıştırın)');
      expect(members.difference(_keys(en)), isEmpty,
          reason: '$file: Dart\'ta olup ARB\'de olmayan anahtarlar');
    }
  });
}
