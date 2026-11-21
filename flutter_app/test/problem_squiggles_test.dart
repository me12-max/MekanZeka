import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/state/problem_navigation.dart';
import 'package:mekanzeka_app/state/problems_state.dart';
import 'package:mekanzeka_app/ui/widgets/problem_squiggles.dart';

ProblemItem _p(int line, int col, int? endLine, int? endCol,
        {ProblemSeverity sev = ProblemSeverity.error, String path = 'a.rs'}) =>
    ProblemItem(
      id: '$line:$col',
      message: 'm',
      severity: sev,
      path: path,
      line: line,
      column: col,
      endLine: endLine,
      endColumn: endCol,
    );

/// Span ağacındaki (metin, altı çizili mi) yaprakları sırayla toplar.
List<(String, bool)> _leaves(InlineSpan span) {
  final out = <(String, bool)>[];
  span.visitChildren((s) {
    if (s is TextSpan && s.text != null && s.text!.isNotEmpty) {
      out.add((s.text!, s.style?.decoration == TextDecoration.underline));
    }
    return true;
  });
  return out;
}

void main() {
  group('problemRangesByLine', () {
    test('tek satır: 1 tabanlı → 0 tabanlı, bitiş hariç', () {
      final r = problemRangesByLine([_p(3, 5, 3, 9)], 'a.rs');
      expect(r.keys, [2]);
      expect(r[2]!.single.start, 4);
      expect(r[2]!.single.end, 8);
    });

    test('sıfır genişlik / bitişsiz: başlangıçtan 1 karakter', () {
      expect(problemRangesByLine([_p(1, 3, 1, 3)], 'a.rs')[0]!.single.end, 3);
      expect(problemRangesByLine([_p(1, 3, null, null)], 'a.rs')[0]!.single.end, 3);
    });

    test('çok satırlı: ilk satır sona, orta tam, son satır bitişe kadar', () {
      final r = problemRangesByLine([_p(2, 4, 4, 3)], 'a.rs');
      expect(r.keys.toList()..sort(), [1, 2, 3]);
      expect((r[1]![0].start, r[1]![0].end), (3, kLineEnd));
      expect((r[2]![0].start, r[2]![0].end), (0, kLineEnd));
      expect((r[3]![0].start, r[3]![0].end), (0, 2));
    });

    test('hint/info, başka dosya ve satırsız sorunlar atlanır; hata önce gelir',
        () {
      final r = problemRangesByLine([
        _p(1, 1, 1, 2, sev: ProblemSeverity.warning),
        _p(1, 5, 1, 6),
        _p(1, 1, 1, 2, sev: ProblemSeverity.info),
        _p(1, 1, 1, 2, sev: ProblemSeverity.hint),
        _p(1, 1, 1, 2, path: 'b.rs'),
      ], 'a.rs');
      expect(r[0]!.map((e) => e.severity),
          [ProblemSeverity.error, ProblemSeverity.warning]);
    });
  });

  group('applySquiggles', () {
    const red = Color(0xFFFF0000);

    test('metin değişmez; yalnızca aralık altı çizilir', () {
      final base = TextSpan(
        style: const TextStyle(color: Colors.blue),
        children: const [
          TextSpan(text: 'let '),
          TextSpan(text: 'x', style: TextStyle(color: Colors.green)),
          TextSpan(text: ' = 1;'),
        ],
      );
      final out = applySquiggles(base, const [ProblemSquiggle(2, 5, red)]);
      expect(out.toPlainText(), 'let x = 1;');
      // 2..5 (bitiş hariç) → 't', ' ', 'x'
      expect(_leaves(out), [
        ('le', false),
        ('t ', true),
        ('x', true),
        (' = 1;', false),
      ]);
    });

    test('vurgu rengi korunur, alt çizgi rengi sorun rengidir', () {
      final out = applySquiggles(
        const TextSpan(children: [
          TextSpan(text: 'abc', style: TextStyle(color: Colors.green)),
        ]),
        const [ProblemSquiggle(0, 3, red)],
      );
      final mid = out.children!.single as TextSpan;
      expect(mid.style?.color, Colors.green);
      final leaf = mid.children!.single as TextSpan;
      expect(leaf.style?.decorationColor, red);
      expect(leaf.style?.decorationStyle, TextDecorationStyle.wavy);
    });

    test('satır sonuna kadar sentinel ve çakışmada ilk aralık kazanır', () {
      const blue = Color(0xFF0000FF);
      final out = applySquiggles(
        const TextSpan(text: 'abcdef'),
        const [ProblemSquiggle(2, kLineEnd, red), ProblemSquiggle(0, 4, blue)],
      );
      expect(out.toPlainText(), 'abcdef');
      final kids = out.children!.cast<TextSpan>();
      expect(kids.map((k) => k.text), ['ab', 'cd', 'ef']);
      expect(kids[0].style?.decorationColor, blue);
      expect(kids[1].style?.decorationColor, red);
      expect(kids[2].style?.decorationColor, red);
    });

    test('kesişmeyen aralıkta span aynen döner', () {
      const span = TextSpan(text: 'abc');
      expect(identical(applySquiggles(span, const [ProblemSquiggle(10, 12, red)]), span),
          isTrue);
      expect(identical(applySquiggles(span, const []), span), isTrue);
    });
  });

  test('squigglesEqual değer eşitliği kullanır', () {
    const red = Color(0xFFFF0000);
    Map<int, List<ProblemSquiggle>> m() => {0: [const ProblemSquiggle(1, 2, red)]};
    expect(squigglesEqual(m(), m()), isTrue);
    expect(squigglesEqual(m(), {0: [const ProblemSquiggle(1, 3, red)]}), isFalse);
    expect(squigglesEqual(m(), const {}), isFalse);
  });
}
