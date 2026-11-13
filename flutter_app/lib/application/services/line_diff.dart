import 'diff_stats.dart';

/// İki metnin satır tabanlı birleşik (unified) diff'i — git'e ihtiyaç duymaz.
///
/// LCS (en uzun ortak alt dizi) ile hesaplanır. Çok büyük girdilerde
/// (`n*m` > [maxCells]) kaba bir "tümü değişti" özetine düşer; bellek
/// patlamasın. Bağlam satırı sayısı [context].
DiffExcerpt diffTexts(
  String? before,
  String? after, {
  int context = 3,
  int maxLines = 120,
  int maxCells = 4000000,
}) {
  final a = _lines(before);
  final b = _lines(after);
  final ops = _ops(a, b, maxCells);
  return _toExcerpt(ops, context, maxLines);
}

/// Editör kenar çubuğu için satır işareti.
enum LineMark { added, modified, deleted }

/// `after` metninin satırları için işaretler (anahtar: 0 tabanlı satır dizini).
///
/// * yalnızca eklenen satırlar → `added`
/// * silinip yerine yazılanlar → `modified` (yeni satırlar)
/// * yalnızca silinenler → silinen yerin hemen altındaki satır `deleted`
///
/// Çok büyük girdilerde (`n*m` > [maxCells]) KABA bir tahmin üretmek yerine
/// boş döner: yanlış işaret göstermektense hiç göstermemek tercih edilir.
Map<int, LineMark> lineMarks(
  String? before,
  String? after, {
  int maxCells = 250000,
}) {
  final a = _lines(before);
  final b = _lines(after);
  if (b.isEmpty) return const {};
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  var endA = a.length;
  var endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }
  if ((endA - start) * (endB - start) > maxCells) return const {};

  final rows = _ops(a, b, maxCells);
  final marks = <int, LineMark>{};
  var newIndex = 0;
  var i = 0;
  while (i < rows.length) {
    if (rows[i].op == _Op.same) {
      newIndex++;
      i++;
      continue;
    }
    var dels = 0;
    var adds = 0;
    final firstNew = newIndex;
    while (i < rows.length && rows[i].op != _Op.same) {
      if (rows[i].op == _Op.del) {
        dels++;
      } else {
        adds++;
        newIndex++;
      }
      i++;
    }
    if (adds > 0) {
      final kind = dels > 0 ? LineMark.modified : LineMark.added;
      for (var k = 0; k < adds; k++) {
        marks[firstNew + k] = kind;
      }
    } else if (dels > 0) {
      final at = firstNew >= b.length ? b.length - 1 : firstNew;
      marks.putIfAbsent(at, () => LineMark.deleted);
    }
  }
  return marks;
}

enum _Op { same, del, add }

class _Row {
  const _Row(this.op, this.text);
  final _Op op;
  final String text;
}

List<String> _lines(String? text) {
  if (text == null || text.isEmpty) return const [];
  final parts = text.split('\n');
  // Sondaki '\n' fazladan boş satır üretmesin.
  if (parts.isNotEmpty && parts.last.isEmpty) parts.removeLast();
  return parts;
}

List<_Row> _ops(List<String> a, List<String> b, int maxCells) {
  // Ortak baş/son kırpılır: tipik küçük düzenlemelerde LCS çok küçülür.
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  var endA = a.length;
  var endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }
  final midA = a.sublist(start, endA);
  final midB = b.sublist(start, endB);

  final rows = <_Row>[
    for (var i = 0; i < start; i++) _Row(_Op.same, a[i]),
  ];

  if (midA.length * midB.length > maxCells) {
    rows
      ..addAll(midA.map((t) => _Row(_Op.del, t)))
      ..addAll(midB.map((t) => _Row(_Op.add, t)));
  } else {
    rows.addAll(_lcs(midA, midB));
  }

  for (var i = endA; i < a.length; i++) {
    rows.add(_Row(_Op.same, a[i]));
  }
  return rows;
}

List<_Row> _lcs(List<String> a, List<String> b) {
  final n = a.length;
  final m = b.length;
  if (n == 0) return [for (final t in b) _Row(_Op.add, t)];
  if (m == 0) return [for (final t in a) _Row(_Op.del, t)];

  // dp[i][j] = a[i..] ile b[j..] için LCS uzunluğu.
  final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = a[i] == b[j]
          ? dp[i + 1][j + 1] + 1
          : (dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }
  final out = <_Row>[];
  var i = 0;
  var j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      out.add(_Row(_Op.same, a[i]));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      out.add(_Row(_Op.del, a[i]));
      i++;
    } else {
      out.add(_Row(_Op.add, b[j]));
      j++;
    }
  }
  while (i < n) {
    out.add(_Row(_Op.del, a[i++]));
  }
  while (j < m) {
    out.add(_Row(_Op.add, b[j++]));
  }
  return out;
}

DiffExcerpt _toExcerpt(List<_Row> rows, int context, int maxLines) {
  var added = 0;
  var removed = 0;
  for (final r in rows) {
    if (r.op == _Op.add) added++;
    if (r.op == _Op.del) removed++;
  }
  if (added == 0 && removed == 0) {
    return const DiffExcerpt(lines: [], hidden: 0, added: 0, removed: 0);
  }

  // Değişikliğe `context` satırdan uzak "same" satırlar gizlenir.
  final keep = List<bool>.filled(rows.length, false);
  for (var i = 0; i < rows.length; i++) {
    if (rows[i].op == _Op.same) continue;
    final lo = i - context < 0 ? 0 : i - context;
    final hi = i + context >= rows.length ? rows.length - 1 : i + context;
    for (var k = lo; k <= hi; k++) {
      keep[k] = true;
    }
  }

  final all = <String>[];
  var oldLine = 1;
  var newLine = 1;
  var i = 0;
  while (i < rows.length) {
    if (!keep[i]) {
      if (rows[i].op != _Op.add) oldLine++;
      if (rows[i].op != _Op.del) newLine++;
      i++;
      continue;
    }
    // Bir hunk: ardışık tutulan satırlar.
    var j = i;
    var oldCount = 0;
    var newCount = 0;
    final body = <String>[];
    while (j < rows.length && keep[j]) {
      final r = rows[j];
      switch (r.op) {
        case _Op.same:
          body.add(' ${r.text}');
          oldCount++;
          newCount++;
        case _Op.del:
          body.add('-${r.text}');
          oldCount++;
        case _Op.add:
          body.add('+${r.text}');
          newCount++;
      }
      j++;
    }
    all.add('@@ -$oldLine,$oldCount +$newLine,$newCount @@');
    all.addAll(body);
    oldLine += oldCount;
    newLine += newCount;
    i = j;
  }

  final shown = all.length <= maxLines ? all : all.sublist(0, maxLines);
  return DiffExcerpt(
    lines: shown,
    hidden: all.length - shown.length,
    added: added,
    removed: removed,
  );
}
