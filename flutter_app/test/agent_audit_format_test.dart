import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/agent/agent_models.dart';
import 'package:mekanzeka_app/application/services/agent_audit_format.dart';
import 'package:mekanzeka_app/application/services/attachment_naming.dart';
import 'package:mekanzeka_app/core/app_error.dart';

void main() {
  group('toolPreviewFromAudit', () {
    test('başarılı çağrıda output.preview döner', () {
      const json = '{"ToolInvoked":{"tool_name":"read_file","success":true,'
          '"error":null,"arguments":["a.md"],'
          '"output":{"bytes":3,"sha256":"x","preview":"merhaba"}}}';
      expect(toolPreviewFromAudit(json), 'merhaba');
    });

    test('başarısız çağrıda error döner', () {
      const json = '{"ToolInvoked":{"tool_name":"x","success":false,'
          '"error":"izin yok","arguments":[],"output":null}}';
      expect(toolPreviewFromAudit(json), 'izin yok');
    });

    test('ilgisiz / bozuk JSON null döner', () {
      expect(toolPreviewFromAudit('{"ExecutionCompleted":null}'), isNull);
      expect(toolPreviewFromAudit('not json'), isNull);
      expect(toolPreviewFromAudit(''), isNull);
    });
  });

  group('completionNote', () {
    AgentToolActivity act(String id, String? detail) => AgentToolActivity(
          id: id,
          kind: AgentToolKind.file,
          summary: 'adım $id',
          detail: detail,
        );

    test('agent özeti varsa nihai cevap odur (araç çıktısı değil)', () {
      final note = completionNote(
        [act('1', 'ham çıktı')],
        summary: '  CHANGES.md içinde 3 kez geçiyor.  ',
      );
      expect(note, 'CHANGES.md içinde 3 kez geçiyor.');
    });

    test('boş özet araç çıktısı notuna düşer', () {
      final note = completionNote([act('1', 'ham çıktı')], summary: '   ');
      expect(note, contains('ham çıktı'));
    });

    test('çıktı yoksa sade mesaj', () {
      expect(completionNote([act('1', null)]), 'Görev tamamlandı.');
    });

    test('son çıktıyı kırparak gösterir', () {
      final note = completionNote([act('1', 'ilk'), act('2', 'x' * 700)]);
      expect(note, contains('(2 adım)'));
      expect(note, contains('adım 2'));
      expect(note, isNot(contains('ilk')));
      expect(note, endsWith('…'));
    });
  });

  group('userFacingError', () {
    test('Android exec izin hatası sadeleşir', () {
      final msg = userFacingError(
        'io error: Permission denied (os error 13)',
      );
      expect(msg, contains('harici program'));
      expect(msg, isNot(contains('os error')));
    });

    test('git "repo yok" metni değişmeden geçer (SCM bunu arıyor)', () {
      expect(
        userFacingError('fatal: not a git repository'),
        'fatal: not a git repository',
      );
    });
  });

  group('withTimestampSuffix', () {
    test('uzantıyı korur', () {
      expect(withTimestampSuffix('CHANGES.md', 5), 'CHANGES_5.md');
      expect(withTimestampSuffix('a.tar.gz', 5), 'a.tar_5.gz');
    });

    test('uzantısız ve gizli dosya adları', () {
      expect(withTimestampSuffix('Makefile', 5), 'Makefile_5');
      expect(withTimestampSuffix('.env', 5), '.env_5');
    });
  });

  group('approvalDescription', () {
    test('gerekçe ve komut birlikte gösterilir', () {
      expect(
        approvalDescription("'rm' için izin yok", ['rm', 't.txt']),
        "'rm' için izin yok\n\n\$ rm t.txt",
      );
    });

    test('GitHub/görev araçlarında "\$" öneki kullanılmaz', () {
      expect(
        approvalDescription('r', ['build_apk.yml', 'main'], toolName: 'gh_workflow_dispatch'),
        'r\n\nArgümanlar: build_apk.yml main',
      );
      expect(
        approvalDescription('', ['x'], toolName: 'task_submit'),
        'Argümanlar: x',
      );
      expect(approvalDescription('', ['ls'], toolName: 'terminal'), '\$ ls');
    });

    test('yalnızca gerekçe / yalnızca komut', () {
      expect(approvalDescription('neden', const []), 'neden');
      expect(approvalDescription('', ['ls']), '\$ ls');
    });
  });

  group('objective ayrıştırma (geri yüklenen oturumlar)', () {
    const header =
        'Attached files (copied into the workspace; read them with workspace '
        'tools using these relative paths):';

    test('ek yoksa metin olduğu gibi', () {
      expect(objectiveToDisplay('  merhaba  '), 'merhaba');
      expect(sessionTitleFromObjective('merhaba'), 'merhaba');
    });

    test('ekli objective: dahili yol gösterilmez, yalnızca dosya adı', () {
      final o = 'kaç kez geçiyor?\n\n$header\n'
          '- CHANGES.md: attachments/CHANGES.md\n'
          '- a b.txt (could not be copied into the workspace)';
      expect(
        objectiveToDisplay(o),
        'kaç kez geçiyor?\n📎 CHANGES.md\n📎 a b.txt',
      );
      expect(objectiveToDisplay(o), isNot(contains('attachments/')));
      expect(parseObjective(o).text, 'kaç kez geçiyor?');
    });

    test('yalnızca ek: başlık ilk dosya adı olur', () {
      final o = '$header\n- notlar.txt: attachments/notlar.txt';
      expect(parseObjective(o).text, isEmpty);
      expect(sessionTitleFromObjective(o), 'notlar.txt');
      expect(objectiveToDisplay(o), '📎 notlar.txt');
    });

    test('eski başlık biçimi de ayrıştırılır', () {
      const o = 'oku\n\nAttached files (use workspace tools to read when path '
          'is available):\n- x.md: /data/user/0/app/cache/x.md';
      expect(objectiveToDisplay(o), 'oku\n📎 x.md');
    });

    test('uzun başlık 48 karakterde kırpılır', () {
      final t = sessionTitleFromObjective('a' * 80);
      expect(t.length, 49);
      expect(t, endsWith('…'));
    });
  });

  group('approvalPreview / approvalDescription(toolName)', () {
    test('workspace_write içeriği + satır/karakter sayısını gösterir', () {
      final t = approvalDescription(
        'yazma onayı',
        ['a.txt', 'satir1\nsatir2'],
        toolName: 'workspace_write',
      );
      expect(t, startsWith('yazma onayı\n\n'));
      expect(t, contains('Dosya yazılacak: a.txt (13 karakter, 2 satır)'));
      expect(t, contains('+ satir1'));
      expect(t, contains('+ satir2'));
    });

    test('uzun içerik 12 satırda kesilir ve fazlası belirtilir', () {
      final content = List.generate(20, (i) => 'l$i').join('\n');
      final t = approvalPreview('workspace_write', ['a.txt', content])!;
      expect(t, contains('+ l11'));
      expect(t, isNot(contains('+ l12')));
      expect(t, contains('(+8 satır)'));
    });

    test('workspace_patch bul/değiştir farkını - / + ile gösterir', () {
      final t = approvalPreview('workspace_patch', [
        'a.txt',
        '[{"find":"eski","replace":"yeni","expected_matches":1}]',
      ])!;
      expect(t, contains('1 değişiklik'));
      expect(t, contains('- eski'));
      expect(t, contains('+ yeni'));
    });

    test('bozuk patch JSON null döner (komut satırına düşer)', () {
      expect(approvalPreview('workspace_patch', ['a.txt', 'json değil']), isNull);
      final t = approvalDescription('r', ['a.txt', 'json değil'],
          toolName: 'workspace_patch');
      expect(t, contains('\$ a.txt json değil'));
    });

    test('silme, taşıma, commit, workflow', () {
      expect(approvalPreview('workspace_delete', ['x']), 'Silinecek: x');
      expect(approvalPreview('workspace_rename', ['a', 'b']), 'Taşınacak: a → b');
      expect(approvalPreview('workspace_git_commit', ['düzeltme']),
          'Commit oluşturulacak:\ndüzeltme');
      final w = approvalPreview('workflow_run', [
        'yedek',
        '[{"id":"a","name":"Kopyala","type":"wasm"},{"id":"b","type":"wasm"}]',
      ])!;
      expect(w, contains('yedek (2 adım)'));
      expect(w, contains('• Kopyala'));
      expect(w, contains('• b'));
    });

    test('terminal ve tanınmayan araç eski davranışta kalır', () {
      expect(approvalPreview('terminal', ['ls']), isNull);
      expect(
        approvalDescription('r', ['ls', '-la'], toolName: 'terminal'),
        'r\n\n\$ ls -la',
      );
    });
  });
}
