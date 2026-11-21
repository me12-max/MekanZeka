import '../../src/rust/api/mekanzeka.dart' as rust;

/// Bir git diff'inin ekranda gösterilecek kısa özeti.
class DiffExcerpt {
  const DiffExcerpt({
    required this.lines,
    required this.hidden,
    required this.added,
    required this.removed,
  });

  /// Gösterilecek satırlar: hunk başlıkları (`@@ …`) ve `+`/`-`/` ` satırları.
  final List<String> lines;

  /// Sınır nedeniyle gösterilmeyen satır sayısı.
  final int hidden;
  final int added;
  final int removed;

  bool get isEmpty => lines.isEmpty && hidden == 0;
}

/// `files` içindeki tüm hunk'lardan özet çıkarır. Sayımlar TÜM diff üzerinden
/// yapılır (kırpılan kısım dahil); yalnızca [lines] [maxLines] ile sınırlanır.
///
/// `+++`/`---` dosya başlıkları ve `\ No newline…` satırları sayılmaz.
DiffExcerpt excerptDiff(
  Iterable<rust.GitDiffFileDto> files, {
  int maxLines = 120,
}) {
  final shown = <String>[];
  var total = 0;
  var added = 0;
  var removed = 0;
  for (final f in files) {
    for (final h in f.hunks) {
      total++;
      if (shown.length < maxLines) shown.add(h.header);
      for (final line in h.lines) {
        if (line.startsWith(r'\')) continue;
        if (line.startsWith('+') && !line.startsWith('+++')) {
          added++;
        } else if (line.startsWith('-') && !line.startsWith('---')) {
          removed++;
        }
        total++;
        if (shown.length < maxLines) shown.add(line);
      }
    }
  }
  return DiffExcerpt(
    lines: shown,
    hidden: total - shown.length,
    added: added,
    removed: removed,
  );
}
