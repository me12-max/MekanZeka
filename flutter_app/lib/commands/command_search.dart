import 'command.dart';

/// Komut paleti için sıralı arama.
///
/// Boş sorguda: son kullanılanlar (en yeni üstte), sonra kategori + başlık.
/// Doluysa: başlıkta önek > kelime başı > alt dize > harf dizisi (subsequence)
/// eşleşmesi; kimlik/kategori/açıklama eşleşmeleri daha düşük puanlıdır.
/// Eşleşmeyenler elenir. Eşit puanda son kullanılan öne geçer.
List<Command> rankCommands(
  List<Command> all,
  String query, {
  List<String> recents = const [],
}) {
  int recency(Command c) {
    final i = recents.indexOf(c.id);
    return i < 0 ? recents.length + 1 : i;
  }

  final q = query.trim().toLowerCase();
  if (q.isEmpty) {
    final out = [...all]..sort((a, b) {
        final r = recency(a).compareTo(recency(b));
        if (r != 0) return r;
        final c = a.category.compareTo(b.category);
        return c != 0 ? c : a.title.compareTo(b.title);
      });
    return out;
  }

  final scored = <(Command, int)>[];
  for (final c in all) {
    final s = _score(c, q);
    if (s > 0) scored.add((c, s));
  }
  scored.sort((a, b) {
    final d = b.$2.compareTo(a.$2);
    if (d != 0) return d;
    final r = recency(a.$1).compareTo(recency(b.$1));
    if (r != 0) return r;
    final l = a.$1.title.length.compareTo(b.$1.title.length);
    return l != 0 ? l : a.$1.title.compareTo(b.$1.title);
  });
  return [for (final e in scored) e.$1];
}

int _score(Command c, String q) {
  final title = c.title.toLowerCase();
  var best = 0;
  void take(int s) {
    if (s > best) best = s;
  }

  if (title == q) take(1000);
  if (title.startsWith(q)) take(900);
  if (_wordStart(title, q)) take(800);
  if (title.contains(q)) take(700);
  if (_subsequence(title, q)) take(500);
  if (c.category.toLowerCase().contains(q)) take(300);
  if (c.id.toLowerCase().contains(q)) take(250);
  if (c.description?.toLowerCase().contains(q) ?? false) take(200);
  return best;
}

bool _wordStart(String text, String q) {
  var i = text.indexOf(q);
  while (i >= 0) {
    if (i == 0 || !_isAlnum(text.codeUnitAt(i - 1))) return true;
    i = text.indexOf(q, i + 1);
  }
  return false;
}

bool _isAlnum(int u) =>
    (u >= 0x30 && u <= 0x39) || (u >= 0x61 && u <= 0x7a) || u > 0x7f;

bool _subsequence(String text, String q) {
  var j = 0;
  for (var i = 0; i < text.length && j < q.length; i++) {
    if (text[i] == q[j]) j++;
  }
  return j == q.length;
}
