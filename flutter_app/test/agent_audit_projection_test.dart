import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/agent/agent_models.dart';
import 'package:mekanzeka_app/application/services/agent_audit_projection.dart';

String _invoked(String tool, List<String> args, {bool ok = true}) {
  final a = args.map((e) => '"$e"').join(',');
  return '{"ToolInvoked":{"tool_name":"$tool","success":$ok,'
      '"error":${ok ? 'null' : '"hata"'},"arguments":[$a],'
      '"output":${ok ? '{"bytes":1,"sha256":"x","preview":"tamam"}' : 'null'}}}';
}

String _paused(String tool, List<String> args) {
  final a = args.map((e) => '"$e"').join(',');
  return '{"ExecutionPaused":{"approval_id":"u1","tool_name":"$tool",'
      '"reason":"onay","arguments":[$a]}}';
}

AuditRecord _rec(String id, String kind, String json, {String summary = 's'}) =>
    AuditRecord(id: id, kindLabel: kind, summary: summary, detailsJson: json);

void main() {
  group('projectAudit — etkinlik ve adımlar', () {
    test('yalnızca araç çağrıları adım olur; governor/yaşam döngüsü gürültüsü elenir', () {
      final p = projectAudit([
        _rec('1', 'governor_decision',
            '{"GovernorDecision":{"tool_name":"workspace_read","decision":"allow","reason":null,"arguments":["a"]}}'),
        _rec('2', 'tool_invoked', _invoked('workspace_read', ['a.txt'])),
        _rec('3', 'execution_completed', '"ExecutionCompleted"'),
      ]);
      expect(p.activity.map((a) => a.id), ['2']);
      expect(p.steps.map((s) => s.id), ['2']);
      expect(p.steps.single.title, 'Oku: a.txt');
      expect(p.steps.single.status, AgentTaskStatus.completed);
      expect(p.activity.single.path, 'a.txt');
      expect(p.activity.single.kind, AgentToolKind.file);
      expect(p.activity.single.detail, 'tamam');
    });

    test('başarısız araç çağrısı failed adım/etkinlik olur', () {
      final p = projectAudit([
        _rec('1', 'tool_invoked', _invoked('terminal', ['ls', '-la'], ok: false)),
      ]);
      expect(p.steps.single.status, AgentTaskStatus.failed);
      expect(p.activity.single.status, AgentToolStatus.failed);
      expect(p.steps.single.title, r'$ ls -la');
      expect(p.activity.single.kind, AgentToolKind.terminal);
      expect(p.activity.single.detail, 'hata');
    });

    test('execution_summary özet olur, etkinliğe girmez', () {
      final p = projectAudit([
        _rec('1', 'execution_summary', '{"ExecutionSummary":{"text":"x"}}',
            summary: 'Üç dosya bulundu.'),
      ]);
      expect(p.summary, 'Üç dosya bulundu.');
      expect(p.activity, isEmpty);
      expect(p.steps, isEmpty);
    });

    test('bozuk detay çökmez; araç adı olmadan güvenli varsayılan', () {
      final p = projectAudit([
        _rec('1', 'tool_invoked', 'bozuk json', summary: 'özet'),
      ]);
      expect(p.activity.single.summary, 'özet');
      expect(p.steps.single.status, AgentTaskStatus.completed);
      expect(p.changes, isEmpty);
    });
  });

  group('projectAudit — onay akışı', () {
    test('bekleyen onay running adım + pending etkinlik; risk işaretli', () {
      final p = projectAudit([
        _rec('1', 'execution_paused', _paused('workspace_delete', ['a.txt'])),
      ]);
      expect(p.activity.single.status, AgentToolStatus.pending);
      expect(p.activity.single.risk, 'high');
      expect(p.steps.single.status, AgentTaskStatus.running);
      expect(p.steps.single.title, contains('onay bekliyor'));
    });

    test('onaydan sonra bekleyen kayıt kalkar, gerçek çağrı yerini alır', () {
      final p = projectAudit([
        _rec('1', 'execution_paused', _paused('workspace_delete', ['a.txt'])),
        _rec('2', 'execution_resumed', '{"ExecutionResumed":{"approval_id":"u1"}}'),
        _rec('3', 'tool_invoked', _invoked('workspace_delete', ['a.txt'])),
      ]);
      expect(p.activity.map((a) => a.id), ['3']);
      expect(p.steps.map((s) => s.id), ['3']);
    });

    test('reddedilen onay failed olur ve etiketlenir', () {
      final p = projectAudit([
        _rec('1', 'execution_paused', _paused('workspace_git_commit', ['mesaj'])),
        _rec('2', 'approval_denied',
            '{"ApprovalDenied":{"approval_id":"u1","reason":"r"}}'),
      ]);
      expect(p.activity.single.status, AgentToolStatus.failed);
      expect(p.activity.single.detail, 'Kullanıcı reddetti');
      expect(p.steps.single.status, AgentTaskStatus.failed);
      expect(p.steps.single.title, contains('reddedildi'));
      expect(p.steps.single.title, isNot(contains('onay bekliyor')));
    });
  });

  group('projectAudit — dosya değişiklikleri', () {
    List<String> kinds(AgentAuditProjection p) =>
        [for (final c in p.changes) '${c.kind}:${c.path}'];

    test('yazma/yama M, oluşturma A; okuma değişiklik değildir', () {
      final p = projectAudit([
        _rec('1', 'tool_invoked', _invoked('workspace_read', ['r.txt'])),
        _rec('2', 'tool_invoked', _invoked('workspace_write', ['w.txt', 'x'])),
        _rec('3', 'tool_invoked', _invoked('workspace_patch', ['p.txt', '[]'])),
        _rec('4', 'tool_invoked', _invoked('workspace_create_file', ['n.txt'])),
      ]);
      expect(kinds(p), ['M:w.txt', 'M:p.txt', 'A:n.txt']);
    });

    test('oluşturulup düzenlenen A kalır; oluşturulup silinen listeden düşer', () {
      final p = projectAudit([
        _rec('1', 'tool_invoked', _invoked('workspace_create_file', ['a.txt'])),
        _rec('2', 'tool_invoked', _invoked('workspace_write', ['a.txt', 'x'])),
        _rec('3', 'tool_invoked', _invoked('workspace_create_file', ['b.txt'])),
        _rec('4', 'tool_invoked', _invoked('workspace_delete', ['b.txt'])),
      ]);
      expect(kinds(p), ['A:a.txt']);
    });

    test('mevcut dosyayı silmek D; taşıma eski D + yeni A', () {
      final p = projectAudit([
        _rec('1', 'tool_invoked', _invoked('workspace_delete', ['x.txt'])),
        _rec('2', 'tool_invoked', _invoked('workspace_rename', ['eski.txt', 'yeni.txt'])),
      ]);
      expect(kinds(p), ['D:x.txt', 'D:eski.txt', 'A:yeni.txt']);
    });

    test('başarısız yazma değişiklik sayılmaz', () {
      final p = projectAudit([
        _rec('1', 'tool_invoked', _invoked('workspace_write', ['w.txt', 'x'], ok: false)),
      ]);
      expect(p.changes, isEmpty);
    });
  });

  group('buildPlanTasks', () {
    const done = AgentTaskNode(
        id: '1', title: 'Oku: a', status: AgentTaskStatus.completed);

    test('çalışırken gerçek adımların sonuna canlı satır eklenir', () {
      final t = buildPlanTasks(const [done], 'running');
      expect(t.map((n) => n.id), ['1', 'next']);
      expect(t.last.status, AgentTaskStatus.running);
    });

    test('tamamlandıysa ek satır yok', () {
      expect(buildPlanTasks(const [done], 'completed').map((n) => n.id), ['1']);
    });

    test('hata ile bitip son adım başarılıysa başarısız satırı eklenir', () {
      final t = buildPlanTasks(const [done], 'failed');
      expect(t.last.status, AgentTaskStatus.failed);
      // Son adım zaten failed ise tekrar eklenmez.
      const bad = AgentTaskNode(
          id: '2', title: 'x', status: AgentTaskStatus.failed);
      expect(buildPlanTasks(const [bad], 'failed').length, 1);
    });

    test('adım yokken durumuna göre tek satır', () {
      expect(buildPlanTasks(const [], 'running').single.title, 'Plan hazırlanıyor');
      expect(buildPlanTasks(const [], 'completed').single.title, 'Cevap hazırlandı');
      expect(buildPlanTasks(const [], 'failed').single.status, AgentTaskStatus.failed);
      expect(buildPlanTasks(const [], 'cancelled').single.status, AgentTaskStatus.skipped);
    });

    test('girdi listesi değiştirilmez', () {
      final steps = [done];
      buildPlanTasks(steps, 'running');
      expect(steps.length, 1);
    });
  });
}
