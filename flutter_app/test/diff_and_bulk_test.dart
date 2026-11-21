import 'package:flutter_test/flutter_test.dart';
import 'package:mekanzeka_app/agent/agent_models.dart';
import 'package:mekanzeka_app/agent/approval_bulk.dart';
import 'package:mekanzeka_app/application/services/diff_stats.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;

AgentApproval _a(String id, String risk,
        [ApprovalStatus s = ApprovalStatus.pending]) =>
    AgentApproval(
        id: id, title: id, description: '', risk: risk, status: s);

void main() {
  group('excerptDiff', () {
    const file = rust.GitDiffFileDto(
      path: 'a.txt',
      status: 'modified',
      hunks: [
        rust.GitDiffHunkDto(header: '@@ -1,2 +1,2 @@', lines: [
          ' ortak',
          '-eski',
          '+yeni',
          r'\ No newline at end of file',
        ]),
      ],
    );

    test('ekleme/silme sayar, başlık ve satırları döndürür', () {
      final e = excerptDiff(const [file]);
      expect(e.added, 1);
      expect(e.removed, 1);
      expect(e.hidden, 0);
      expect(e.lines.first, '@@ -1,2 +1,2 @@');
      expect(e.lines, contains('+yeni'));
    });

    test('"\\ No newline" satırı ne sayılır ne gösterilir', () {
      final e = excerptDiff(const [file]);
      expect(e.lines.any((l) => l.startsWith(r'\')), false);
    });

    test('sınır aşılınca gizlenen satır sayılır ama sayımlar tam kalır', () {
      final lines = [for (var i = 0; i < 50; i++) '+satır $i'];
      final big = rust.GitDiffFileDto(
        path: 'b.txt',
        status: 'added',
        hunks: [rust.GitDiffHunkDto(header: '@@ -0,0 +1,50 @@', lines: lines)],
      );
      final e = excerptDiff([big], maxLines: 10);
      expect(e.lines.length, 10);
      expect(e.hidden, 41); // 1 başlık + 50 satır - 10
      expect(e.added, 50);
    });

    test('dosya yoksa boş', () {
      expect(excerptDiff(const []).isEmpty, true);
    });
  });

  group('toplu onay', () {
    final all = [
      _a('1', 'low'),
      _a('2', 'medium'),
      _a('3', 'high'),
      _a('4', 'critical'),
      _a('5', 'low', ApprovalStatus.approved),
      _a('6', ''),
    ];

    test('onay yalnızca rutin riskleri kapsar', () {
      expect(bulkApprovableIds(all), ['1', '2', '6']);
    });

    test('red tüm bekleyenleri kapsar, bitmiş olanları değil', () {
      expect(bulkRejectableIds(all), ['1', '2', '3', '4', '6']);
    });

    test('risk büyük/küçük harf ve boşluğa dayanıklı', () {
      expect(isRoutineRisk(' LOW '), true);
      expect(isRoutineRisk('High'), false);
      expect(isRoutineRisk('bilinmeyen'), false);
    });
  });
}
