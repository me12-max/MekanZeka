import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/state/problem_navigation.dart';
import 'package:mekanzeka_app/state/problems_state.dart';

ProblemItem _p(String id, int? line, int? col,
        {String path = 'a.rs',
        ProblemSeverity sev = ProblemSeverity.error}) =>
    ProblemItem(
        id: id, message: id, severity: sev, path: path, line: line, column: col);

void main() {
  gutterTests();
  final items = [
    _p('c', 20, 1),
    _p('a', 3, 5),
    _p('b', 3, 9),
    _p('other', 1, 1, path: 'b.rs'),
    _p('hint', 4, 1, sev: ProblemSeverity.hint),
    _p('noline', null, null),
  ];

  String? next(int l, int c, {bool fwd = true}) => stepProblem(items,
          path: 'a.rs', line: l, column: c, forward: fwd)
      ?.id;

  test('ileri: imleçten sonraki; aynı konum sayılmaz; hint/başka dosya atlanır',
      () {
    expect(next(1, 1), 'a');
    expect(next(3, 5), 'b');
    expect(next(3, 9), 'c');
  });

  test('ileri: sondan başa sarar', () {
    expect(next(20, 1), 'a');
    expect(next(99, 1), 'a');
  });

  test('geri: imleçten önceki; baştan sona sarar', () {
    expect(next(20, 1, fwd: false), 'b');
    expect(next(3, 9, fwd: false), 'a');
    expect(next(3, 5, fwd: false), 'c');
    expect(next(1, 1, fwd: false), 'c');
  });

  test('sütunsuz sorun 1. sütunda sayılır', () {
    final one = [_p('x', 7, null)];
    expect(
        stepProblem(one, path: 'a.rs', line: 7, column: 1, forward: true)?.id,
        'x',
        reason: 'tek aday: aynı konumdan sarılıp kendisine döner');
    expect(
        stepProblem(one, path: 'a.rs', line: 6, column: 40, forward: true)?.id,
        'x');
  });

  test('uygun sorun yoksa null', () {
    expect(
        stepProblem(items, path: 'yok.rs', line: 1, column: 1, forward: true),
        isNull);
    expect(
        stepProblem(const [], path: 'a.rs', line: 1, column: 1, forward: false),
        isNull);
  });
}

void gutterTests() {
  group('gutter', () {
    final items = [
      _p('w', 3, 9, sev: ProblemSeverity.warning),
      _p('e', 3, 2),
      _p('i', 3, 1, sev: ProblemSeverity.info),
      _p('hint', 3, 1, sev: ProblemSeverity.hint),
      _p('elsewhere', 4, 1),
      _p('other', 3, 1, path: 'b.rs'),
    ];

    test('problemsAtLine: yalnızca o satır; hata → uyarı → bilgi', () {
      final r = problemsAtLine(items, path: 'a.rs', line: 2); // 0 tabanlı
      expect(r.map((p) => p.id), ['e', 'w', 'i']);
      expect(problemsAtLine(items, path: 'a.rs', line: 0), isEmpty);
    });

    test('problemLineAtOffset: dokunulan satırı bulur; sorunsuz satır null', () {
      final paras = [
        (index: 0, top: 0.0, height: 20.0),
        (index: 1, top: 20.0, height: 20.0),
        (index: 2, top: 40.0, height: 40.0), // sarılmış satır
      ];
      expect(problemLineAtOffset({1, 2}, paras, 25), 1);
      expect(problemLineAtOffset({1, 2}, paras, 75), 2);
      expect(problemLineAtOffset({1, 2}, paras, 5), isNull);
      expect(problemLineAtOffset({1, 2}, paras, 80), isNull);
    });
  });
}
