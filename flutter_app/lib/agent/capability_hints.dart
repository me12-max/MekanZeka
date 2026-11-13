// Hedef metnindeki fiillerden, açık olmayan ama GEREKLİ görünen yetkileri bulur.
//
// Neden: `workspace_delete` / `workspace_rename` yalnızca `workspace_mutate`
// yetkisi açıkken planlayıcıya gösterilir. Yetki kapalıyken "b.txt sil" denince
// agent aracı görmez, `terminal rm` gibi yan yollara sapar ve başarısız olur.
// Bu yalnızca bir İPUCUDUR: yetkiyi kullanıcı açar, hiçbir şey sessizce açılmaz.

import '../core/agent_capabilities.dart';

/// Türkçe harf farklarını düzleştirip küçük harfe çevirir.
String _fold(String s) => s
    .replaceAll('İ', 'i')
    .replaceAll('I', 'ı')
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('ş', 's')
    .replaceAll('ğ', 'g')
    .replaceAll('ç', 'c')
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u');

const _mutateVerbs = {
  'sil', 'silin', 'silme', 'silmek', 'silip', 'sildir', 'silelim', 'silsin',
  'kaldir', 'kaldirin', 'tasi', 'tasin', 'tasiyip', 'adlandir', 'adini',
  'delete', 'remove', 'rename', 'move', 'mv', 'rm', 'unlink', //
};

const _writeVerbs = {
  'olustur', 'olusturun', 'yaz', 'yazin', 'yazdir', 'ekle', 'duzenle',
  'duzelt', 'guncelle', 'degistir', 'create', 'write', 'edit', 'update',
  'append', 'touch', //
};

/// `objective` için gerekli olup `enabled` içinde OLMAYAN yetki kimlikleri.
List<String> missingCapabilitiesFor(String objective, Set<String> enabled) {
  final tokens = _fold(objective)
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toSet();
  final missing = <String>[];
  if (tokens.any(_mutateVerbs.contains) &&
      !enabled.contains('workspace_mutate')) {
    missing.add('workspace_mutate');
  }
  if (tokens.any(_writeVerbs.contains) && !enabled.contains('workspace_write')) {
    missing.add('workspace_write');
  }
  return missing;
}

/// Yetki kimliği → kullanıcıya gösterilecek ad.
String capabilityLabel(String id) {
  for (final c in kAgentCapabilities) {
    if (c.id == id) return c.label;
  }
  return id;
}
