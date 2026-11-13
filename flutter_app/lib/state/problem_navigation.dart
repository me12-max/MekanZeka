import 'problems_state.dart';

/// F8 / Shift+F8: imleçten sonraki (veya önceki) sorunu bulur.
///
/// - Yalnızca [path] dosyasının hata / uyarı / bilgi sorunları dikkate alınır
///   (`hint` ve satırsız sorunlar atlanır).
/// - [line] ve [column] imlecin **1 tabanlı** konumudur; sorunlar da 1 tabanlıdır.
///   Sütunu olmayan sorun 1. sütunda sayılır.
/// - İmleçle aynı konumdaki sorun "sonraki/önceki" sayılmaz; liste sonunda
///   başa (başında sona) sarılır. Aday yoksa `null`.
ProblemItem? stepProblem(
  List<ProblemItem> items, {
  required String path,
  required int line,
  required int column,
  required bool forward,
}) {
  int colOf(ProblemItem p) => (p.column ?? 1) < 1 ? 1 : (p.column ?? 1);
  int cmp(ProblemItem a, ProblemItem b) {
    final l = a.line!.compareTo(b.line!);
    return l != 0 ? l : colOf(a).compareTo(colOf(b));
  }

  final c = [
    for (final p in items)
      if (p.path == path &&
          p.line != null &&
          p.line! >= 1 &&
          p.severity != ProblemSeverity.hint)
        p,
  ]..sort(cmp);
  if (c.isEmpty) return null;

  int cursorCmp(ProblemItem p) {
    final l = p.line!.compareTo(line);
    return l != 0 ? l : colOf(p).compareTo(column);
  }

  if (forward) {
    for (final p in c) {
      if (cursorCmp(p) > 0) return p;
    }
    return c.first;
  }
  for (final p in c.reversed) {
    if (cursorCmp(p) < 0) return p;
  }
  return c.last;
}

/// [path] dosyasında 0 tabanlı [line] satırındaki sorunlar (hata → uyarı →
/// bilgi sırasıyla, sonra sütuna göre). `hint` ve satırsız sorunlar atlanır.
List<ProblemItem> problemsAtLine(
  List<ProblemItem> items, {
  required String path,
  required int line,
}) {
  int rank(ProblemSeverity s) => switch (s) {
        ProblemSeverity.error => 0,
        ProblemSeverity.warning => 1,
        _ => 2,
      };
  return [
    for (final p in items)
      if (p.path == path &&
          p.line == line + 1 &&
          p.severity != ProblemSeverity.hint)
        p,
  ]..sort((a, b) {
      final r = rank(a.severity).compareTo(rank(b.severity));
      return r != 0 ? r : (a.column ?? 1).compareTo(b.column ?? 1);
    });
}

/// Gutter'a dokunulan dikey konumun ([dy], gösterge koordinatlarında) hangi
/// sorunlu satıra denk geldiği (0 tabanlı satır) ya da `null`.
int? problemLineAtOffset(
  Set<int> problemLines,
  Iterable<({int index, double top, double height})> paragraphs,
  double dy,
) {
  for (final p in paragraphs) {
    if (problemLines.contains(p.index) && dy >= p.top && dy < p.top + p.height) {
      return p.index;
    }
  }
  return null;
}

/// Bir satırdaki işaretlenecek aralık: 0 tabanlı, bitiş HARİÇ sütun (UTF-16).
typedef LineRange = ({int start, int end, ProblemSeverity severity});

/// "Satır sonuna kadar" anlamında büyük sentinel (satır uzunluğu bilinmez).
const int kLineEnd = 1 << 30;

/// [path] dosyasının hata/uyarı aralıklarını satıra böler (0 tabanlı satır).
///
/// - Çok satırlı aralık: ilk satır başlangıçtan sonuna, aradakiler tamamen,
///   son satır baştan bitiş sütununa kadar. (Tek tanı en fazla 500 satır.)
/// - Bitişi olmayan / sıfır genişlikli aralık başlangıçtan 1 karakter sayılır.
/// - Aynı satırda hatalar uyarılardan önce gelir.
Map<int, List<LineRange>> problemRangesByLine(
  List<ProblemItem> items,
  String path,
) {
  int nonNeg(int v) => v < 0 ? 0 : v;
  final out = <int, List<LineRange>>{};
  for (final p in items) {
    if (p.path != path || p.line == null || p.line! < 1) continue;
    if (p.severity != ProblemSeverity.error &&
        p.severity != ProblemSeverity.warning) {
      continue;
    }
    final sl = p.line! - 1;
    final sc = nonNeg((p.column ?? 1) - 1);
    var el = (p.endLine ?? p.line!) - 1;
    var ec = p.endColumn == null ? sc : nonNeg(p.endColumn! - 1);
    if (el < sl || (el == sl && ec <= sc)) {
      el = sl;
      ec = sc + 1;
    }
    if (el - sl > 500) el = sl + 500;
    for (var l = sl; l <= el; l++) {
      (out[l] ??= []).add((
        start: l == sl ? sc : 0,
        end: l == el ? ec : kLineEnd,
        severity: p.severity,
      ));
    }
  }
  for (final list in out.values) {
    list.sort((a, b) {
      final r = (a.severity == ProblemSeverity.error ? 0 : 1)
          .compareTo(b.severity == ProblemSeverity.error ? 0 : 1);
      return r != 0 ? r : a.start.compareTo(b.start);
    });
  }
  return out;
}
