import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Katman kuralları: `lib/` içindeki import'lar bu bağımlılık yönlerini
/// aşamaz. Kuralların gerekçesi için `ARCHITECTURE.md`.
///
/// Bir kural ihlal edilirse yeni import'u kaldırmak yerine kodu doğru katmana
/// taşı; gerçekten gerekliyse önce `ARCHITECTURE.md` ve bu tabloyu güncelle.
class _Rule {
  const _Rule(this.from, this.forbidden);

  /// `lib/` altındaki kaynak klasör öneki.
  final String from;

  /// Bu öneklerle başlayan hedeflere import yasak.
  final List<String> forbidden;
}

const _rules = <_Rule>[
  // Saf katmanlar: arayüze ve uygulama orkestrasyonuna bağımlı olamaz.
  _Rule('core/', ['ui/', 'screens/', 'features/', 'application/']),
  _Rule('state/', ['ui/', 'screens/', 'features/', 'application/']),
  _Rule('api/', ['ui/', 'screens/', 'features/', 'application/']),
  _Rule('agent/', ['ui/', 'screens/', 'features/', 'application/']),
  _Rule('editor/', ['ui/', 'screens/', 'features/', 'application/']),
  _Rule('navigation/', ['ui/', 'screens/', 'features/', 'application/']),
  _Rule('commands/', ['ui/', 'screens/', 'features/']),
  // Orkestrasyon katmanı: widget'lara bağımlı olamaz (ui/design tokenları hariç).
  _Rule('application/', [
    'screens/',
    'features/',
    'ui/shell/',
    'ui/views/',
    'ui/overlays/',
    'ui/widgets/',
  ]),
  // Tasarım sistemi en altta durur.
  _Rule('ui/design/', [
    'screens/',
    'features/',
    'application/',
    'state/',
    'commands/',
  ]),
  // Ortak widget'lar özelliklere ve orkestrasyona bağımlı olamaz.
  _Rule('ui/widgets/', ['features/', 'application/']),
  // Özellikler kabuğa ve orkestrasyon köküne bağımlı olamaz.
  // İzin: application/service_scope.dart ve application/services/* (frb_* hariç testte).
  _Rule('features/', [
    'ui/shell/',
    'ui/views/',
    'ui/overlays/',
    'application/application.dart',
    'application/providers.dart',
    'application/persistence.dart',
  ]),
  // Workbench sunumu doğrudan Rust köprüsüne (api/) bağlanamaz.
  _Rule('ui/views/', ['api/']),
  _Rule('ui/shell/', ['api/']),
  _Rule('ui/widgets/', ['api/']),
  _Rule('ui/overlays/', ['api/']),
];

final _importRe = RegExp(
  r"^\s*(?:import|export|part)\s+'([^']+)'",
  multiLine: true,
);

String _norm(String p) => p.replaceAll(r'\', '/');

/// `lib/` göreli hedef yolu; dart:/dış paket ise null.
String? _targetOf(String libRoot, String fileRel, String uri) {
  if (uri.startsWith('dart:')) return null;
  if (uri.startsWith('package:aetheros_app/')) {
    return uri.substring('package:aetheros_app/'.length);
  }
  if (uri.startsWith('package:')) return null;
  final base = Uri.directory('$libRoot/${fileRel.substring(0, fileRel.lastIndexOf('/') + 1)}');
  final resolved = base.resolve(uri).toFilePath();
  final root = Directory(libRoot).absolute.path;
  final abs = File(resolved).absolute.path;
  final rel = _norm(abs.startsWith(root) ? abs.substring(root.length + 1) : abs);
  return rel;
}

Map<String, List<String>> _collectImports() {
  const libRoot = 'lib';
  final root = Directory(libRoot);
  final result = <String, List<String>>{};
  for (final e in root.listSync(recursive: true)) {
    if (e is! File || !e.path.endsWith('.dart')) continue;
    final rel = _norm(e.path).substring('lib/'.length);
    if (rel.startsWith('src/rust/')) continue; // üretilmiş kod
    final targets = <String>[];
    for (final m in _importRe.allMatches(e.readAsStringSync())) {
      final t = _targetOf(libRoot, rel, m.group(1)!);
      if (t != null) targets.add(t);
    }
    result[rel] = targets;
  }
  return result;
}

void main() {
  final imports = _collectImports();

  test('import çözümleme çalışıyor (kurallar boşa geçmesin)', () {
    expect(imports.length, greaterThan(50));
    final edges = imports.values.fold<int>(0, (n, l) => n + l.length);
    expect(edges, greaterThan(150));
    // Bilinen bir kenar: ana kabuk tasarım sistemine bağımlı.
    expect(
      imports['ui/shell/aether_workbench.dart'],
      contains('ui/design/aether_theme.dart'),
    );
  });

  test('statik koyu tema tokenları ui/design dışında kullanılmaz', () {
    // AetherSurfaces/AetherTextColors/AetherBorders yalnızca koyu temayı
    // temsil eder; açık temada koyu diyalog / görünmez metin üretir.
    // Bunun yerine `AetherThemeTokens.of(context)` kullan.
    final banned = RegExp(r'Aether(Surfaces|TextColors|Borders)\s*\.');
    final violations = <String>[];
    for (final e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final rel = _norm(e.path).substring('lib/'.length);
      if (rel.startsWith('ui/design/') || rel.startsWith('src/rust/')) continue;
      if (banned.hasMatch(e.readAsStringSync())) violations.add(rel);
    }
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  test('eski screens/ klasörü yok (her şey features/ altında)', () {
    expect(Directory('lib/screens').existsSync(), isFalse);
  });

  test('feature içinde data/domain, presentation ve ui/ katmanına bağımlı olmaz',
      () {
    final violations = <String>[];
    final inner = RegExp(r'^features/[^/]+/(data|domain)/');
    imports.forEach((file, targets) {
      if (!inner.hasMatch(file)) return;
      for (final t in targets) {
        if (t.contains('/presentation/') || t.startsWith('ui/')) {
          violations.add('$file → $t');
        }
      }
    });
    expect(violations, isEmpty, reason: violations.join('\n'));
  });

  for (final rule in _rules) {
    test('${rule.from} → ${rule.forbidden.join(", ")} import etmez', () {
      final violations = <String>[];
      imports.forEach((file, targets) {
        if (!file.startsWith(rule.from)) return;
        for (final t in targets) {
          if (rule.forbidden.any(t.startsWith)) violations.add('$file → $t');
        }
      });
      expect(violations, isEmpty, reason: violations.join('\n'));
    });
  }

  // ── AetherApi sınırı (Faz 1 ratchet) ─────────────────────────────
  //
  // AetherApi yalnızca application/services içinden import edilebilir.
  // features/ ve ui/ içindeki mevcut dosyalar bilinen borçtur; liste yalnızca
  // küçülebilir. Yeni dosya eklenirse test kırılır — servis katmanını kullan.
  test('AetherApi import yalnızca izinli katman + bilinen borç listesi', () {
    const allowedPrefixes = <String>[
      'api/',
      'application/services/',
    ];

    /// AetherApi import borcu — Faz 3 sonrası boş olmalı.
    const knownDebt = <String>{};

    final importers = <String>[];
    imports.forEach((file, targets) {
      final hitsApi = targets.any(
        (t) => t == 'api/aetheros_api.dart' || t.startsWith('api/aetheros_api'),
      );
      if (!hitsApi) return;
      final allowed = allowedPrefixes.any(file.startsWith);
      if (allowed) return;
      importers.add(file);
    });

    final unexpected = importers.where((f) => !knownDebt.contains(f)).toList()
      ..sort();
    final staleDebt =
        knownDebt.where((f) => !importers.contains(f)).toList()..sort();

    expect(
      unexpected,
      isEmpty,
      reason:
          'Yeni AetherApi import\'u (servis katmanına taşı):\n${unexpected.join('\n')}',
    );
    expect(
      staleDebt,
      isEmpty,
      reason:
          'knownDebt içinde artık AetherApi kullanmayan dosya var — listeden çıkar:\n'
          '${staleDebt.join('\n')}',
    );
  });



  test('features does not import frb_* service implementations', () {
    final bad = <String>[];
    imports.forEach((file, targets) {
      if (!file.startsWith('features/')) return;
      for (final t in targets) {
        if (t.contains('/frb_') || t.startsWith('application/services/frb_')) {
          bad.add('$file → $t');
        }
      }
    });
    expect(bad, isEmpty, reason: bad.join('\n'));
  });


  test('workbench UI does not import legacy_app_theme', () {
    final bad = <String>[];
    imports.forEach((file, targets) {
      if (!(file.startsWith('ui/shell/') ||
          file.startsWith('ui/views/') ||
          file.startsWith('ui/widgets/') ||
          file.startsWith('ui/overlays/'))) {
        return;
      }
      for (final t in targets) {
        if (t.contains('legacy_app_theme')) {
          bad.add('$file → $t');
        }
      }
    });
    expect(bad, isEmpty, reason: bad.join('\n'));
  });


  test('ham Color(0x…) ui/design dışında — borç üst sınırı', () {
    // Ratchet: yeni ham renk eklenmesin. Limit kademeli düşürülür.
    const maxOutsideDesign = 0;
    final re = RegExp(r'Color\s*\(\s*0x');
    var count = 0;
    for (final e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final rel = _norm(e.path).substring('lib/'.length);
      if (rel.startsWith('ui/design/') || rel.startsWith('src/rust/')) continue;
      count += re.allMatches(e.readAsStringSync()).length;
    }
    expect(
      count,
      lessThanOrEqualTo(maxOutsideDesign),
      reason: 'ui/design dışında $count ham Color(0x) — token\'a taşı (limit $maxOutsideDesign)',
    );
  });

}
