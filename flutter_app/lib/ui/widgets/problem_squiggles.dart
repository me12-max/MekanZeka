import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../state/problem_navigation.dart';
import '../../state/problems_state.dart';

/// Bir satırdaki dalgalı alt çizgi aralığı (0 tabanlı, bitiş hariç sütun).
@immutable
class ProblemSquiggle {
  const ProblemSquiggle(this.start, this.end, this.color);

  final int start;
  final int end;
  final Color color;

  @override
  bool operator ==(Object other) =>
      other is ProblemSquiggle &&
      other.start == start &&
      other.end == end &&
      other.color == color;

  @override
  int get hashCode => Object.hash(start, end, color);
}

/// [problemRangesByLine] sonucunu renklerle birleştirir.
Map<int, List<ProblemSquiggle>> problemSquigglesFor(
  List<ProblemItem> items,
  String path, {
  required Color errorColor,
  required Color warningColor,
}) {
  return {
    for (final e in problemRangesByLine(items, path).entries)
      e.key: [
        for (final r in e.value)
          ProblemSquiggle(
            r.start,
            r.end,
            r.severity == ProblemSeverity.error ? errorColor : warningColor,
          ),
      ],
  };
}

bool squigglesEqual(
  Map<int, List<ProblemSquiggle>> a,
  Map<int, List<ProblemSquiggle>> b,
) {
  if (a.length != b.length) return false;
  for (final e in a.entries) {
    final other = b[e.key];
    if (other == null || !listEquals(e.value, other)) return false;
  }
  return true;
}

/// Sözdizimi vurgulu satır span'ını bozmadan [squiggles] aralıklarına dalgalı
/// alt çizgi ekler. Metin (toPlainText) değişmez; vurgu renkleri korunur.
/// Üst üste binen aralıkta listedeki ilk (hata öncelikli) kazanır.
TextSpan applySquiggles(TextSpan span, List<ProblemSquiggle> squiggles) {
  if (squiggles.isEmpty) return span;
  return _walk(span, squiggles, 0).span;
}

({TextSpan span, int end, bool changed}) _walk(
  TextSpan s,
  List<ProblemSquiggle> q,
  int offset,
) {
  // Alt sınıflar (ör. fare izleyen span) kopyalanınca özelliklerini yitirir.
  if (s.runtimeType != TextSpan) {
    return (span: s, end: offset + s.toPlainText().length, changed: false);
  }
  var pos = offset;
  var changed = false;
  List<InlineSpan>? ownPieces;
  final text = s.text;
  if (text != null && text.isNotEmpty) {
    final pieces = _pieces(text, pos, q);
    if (pieces.any((p) => p.style != null)) {
      ownPieces = [for (final p in pieces) TextSpan(text: p.text, style: p.style)];
      changed = true;
    }
    pos += text.length;
  }
  final kids = <InlineSpan>[];
  for (final c in s.children ?? const <InlineSpan>[]) {
    if (c is TextSpan) {
      final r = _walk(c, q, pos);
      kids.add(r.span);
      pos = r.end;
      changed = changed || r.changed;
    } else {
      kids.add(c);
      pos += c.toPlainText().length;
    }
  }
  if (!changed) return (span: s, end: pos, changed: false);
  return (
    span: TextSpan(
      text: ownPieces == null ? s.text : null,
      children: [...?ownPieces, ...kids],
      style: s.style,
      recognizer: s.recognizer,
      mouseCursor: s.mouseCursor,
      onEnter: s.onEnter,
      onExit: s.onExit,
      semanticsLabel: s.semanticsLabel,
      locale: s.locale,
      spellOut: s.spellOut,
    ),
    end: pos,
    changed: true,
  );
}

List<({String text, TextStyle? style})> _pieces(
  String text,
  int offset,
  List<ProblemSquiggle> q,
) {
  final cuts = <int>{0, text.length};
  for (final sq in q) {
    for (final p in [sq.start - offset, sq.end - offset]) {
      if (p > 0 && p < text.length) cuts.add(p);
    }
  }
  final sorted = cuts.toList()..sort();
  final out = <({String text, TextStyle? style})>[];
  for (var i = 0; i + 1 < sorted.length; i++) {
    final a = sorted[i];
    final b = sorted[i + 1];
    ProblemSquiggle? hit;
    for (final sq in q) {
      if (sq.start <= offset + a && offset + b <= sq.end) {
        hit = sq;
        break;
      }
    }
    out.add((
      text: text.substring(a, b),
      style: hit == null
          ? null
          : TextStyle(
              decoration: TextDecoration.underline,
              decorationStyle: TextDecorationStyle.wavy,
              decorationColor: hit.color,
            ),
    ));
  }
  return out;
}
