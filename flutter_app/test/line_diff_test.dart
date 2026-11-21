import 'package:mekanzeka_app/application/services/line_diff.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('aynı metin → boş diff', () {
    expect(diffTexts('a\nb\n', 'a\nb\n').isEmpty, true);
    expect(diffTexts(null, null).isEmpty, true);
    expect(diffTexts('', '').isEmpty, true);
  });

  test('tek satır değişimi: -eski +yeni, sayımlar doğru', () {
    final e = diffTexts('bir\niki\nüç\n', 'bir\nİKİ\nüç\n');
    expect(e.added, 1);
    expect(e.removed, 1);
    expect(e.lines, contains('-iki'));
    expect(e.lines, contains('+İKİ'));
    expect(e.lines, contains(' bir'));
    expect(e.lines.first, startsWith('@@ -1,3 +1,3 @@'));
  });

  test('yeni dosya (before yok) → hepsi +', () {
    final e = diffTexts(null, 'a\nb\n');
    expect(e.added, 2);
    expect(e.removed, 0);
    expect(e.lines, ['@@ -1,0 +1,2 @@', '+a', '+b']);
  });

  test('silinen dosya (after yok) → hepsi -', () {
    final e = diffTexts('a\nb\n', null);
    expect(e.removed, 2);
    expect(e.added, 0);
    expect(e.lines, ['@@ -1,2 +1,0 @@', '-a', '-b']);
  });

  test('uzak değişiklikler ayrı hunk olur, aradaki satırlar gizlenir', () {
    final before = [for (var i = 1; i <= 30; i++) 'satir$i'].join('\n');
    final after = before.replaceFirst('satir2', 'X').replaceFirst('satir29', 'Y');
    final e = diffTexts(before, after);
    expect(e.added, 2);
    expect(e.removed, 2);
    final hunks = e.lines.where((l) => l.startsWith('@@')).length;
    expect(hunks, 2);
    expect(e.lines, isNot(contains(' satir15')), reason: 'bağlam dışı gizli');
  });

  test('ekleme araya yapılınca eski satırlar korunur', () {
    final e = diffTexts('a\nc\n', 'a\nb\nc\n');
    expect(e.added, 1);
    expect(e.removed, 0);
    expect(e.lines, contains('+b'));
  });

  test('çok büyük girdi kaba özete düşer, çökmez', () {
    final a = [for (var i = 0; i < 3000; i++) 'a$i'].join('\n');
    final b = [for (var i = 0; i < 3000; i++) 'b$i'].join('\n');
    final e = diffTexts(a, b, maxCells: 1000);
    expect(e.removed, 3000);
    expect(e.added, 3000);
  });

  test('maxLines aşılınca hidden sayılır', () {
    final e = diffTexts(null, [for (var i = 0; i < 50; i++) 'x$i'].join('\n'),
        maxLines: 10);
    expect(e.lines.length, 10);
    expect(e.hidden, 41);
    expect(e.added, 50);
  });

  group('lineMarks', () {
    test('aynı metin → işaret yok', () {
      expect(lineMarks('a\nb\n', 'a\nb\n'), isEmpty);
    });

    test('eklenen satırlar added', () {
      final m = lineMarks('a\nc\n', 'a\nb\nc\n');
      expect(m, {1: LineMark.added});
    });

    test('değiştirilen satır modified', () {
      final m = lineMarks('a\nb\nc\n', 'a\nX\nc\n');
      expect(m, {1: LineMark.modified});
    });

    test('yalnızca silinen satır, altındaki satırda deleted', () {
      final m = lineMarks('a\nb\nc\n', 'a\nc\n');
      expect(m, {1: LineMark.deleted});
    });

    test('sondaki silme son satıra sıkıştırılır', () {
      final m = lineMarks('a\nb\n', 'a\n');
      expect(m, {0: LineMark.deleted});
    });

    test('yeni dosya: tüm satırlar added', () {
      expect(lineMarks(null, 'x\ny\n'),
          {0: LineMark.added, 1: LineMark.added});
    });

    test('çok büyük girdide yanlış işaret yerine boş döner', () {
      final a = List.generate(800, (i) => 'a$i').join('\n');
      final b = List.generate(800, (i) => 'b$i').join('\n');
      expect(lineMarks(a, b, maxCells: 1000), isEmpty);
    });
  });
}
