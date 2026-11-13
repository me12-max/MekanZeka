import 'dart:convert';

import '../../agent/agent_models.dart';
import 'agent_audit_format.dart' show toolPreviewFromAudit;

/// Rust `AuditEvent`'in projeksiyon için gereken alanları. Saf Dart: köprüye
/// (FRB) bağımlı değil, böylece `flutter test` ile doğrudan sınanır.
class AuditRecord {
  const AuditRecord({
    required this.id,
    required this.kindLabel,
    required this.summary,
    required this.detailsJson,
  });

  final String id;
  final String kindLabel;
  final String summary;
  final String detailsJson;
}

/// Denetim kayıtlarından türetilen oturum görünümü (Faz 3):
/// araç etkinliği, GERÇEK adımlar, dosya değişiklikleri ve agent özeti.
class AgentAuditProjection {
  const AgentAuditProjection({
    required this.activity,
    required this.steps,
    required this.changes,
    this.summary,
  });

  final List<AgentToolActivity> activity;

  /// `activity` ile birebir aynı sırada/uzunlukta: her araç çağrısı bir adım.
  final List<AgentTaskNode> steps;
  final List<AgentChangeEntry> changes;

  /// Agent'ın "hedef tamamlandı" özeti (modelin iddiası).
  final String? summary;
}

/// Denetim kayıtlarını (eskiden yeniye) oturum görünümüne çevirir.
///
/// - Yalnızca araç çağrıları etkinlik/adım olur: `tool_invoked` (tamamlandı /
///   başarısız) ve `execution_paused` (onay bekliyor). Governor kararları,
///   yaşam döngüsü olayları gürültüdür; hata zaten `tool_invoked`'da vardır.
/// - Onaydan sonra (`execution_resumed`) bekleyen kayıt kalkar, yerini gerçek
///   `tool_invoked` alır; reddedilirse (`approval_denied`) başarısız olur.
/// - Dosya değişiklikleri yalnızca BAŞARILI yazma araçlarından çıkarılır.
AgentAuditProjection projectAudit(List<AuditRecord> records) {
  final activity = <AgentToolActivity>[];
  final steps = <AgentTaskNode>[];
  final changes = <String, String>{};
  String? summary;
  int? pausedAt;

  for (final e in records) {
    switch (e.kindLabel) {
      case 'execution_summary':
        summary = e.summary;
        break;

      case 'tool_invoked':
        {
          final v = _variant(e.detailsJson, 'ToolInvoked');
          final tool = _str(v?['tool_name']);
          final args = _args(v);
          final ok = v == null ? true : v['success'] == true;
          activity.add(
            AgentToolActivity(
              id: e.id,
              kind: toolKindFor(tool),
              summary: e.summary.isNotEmpty
                  ? e.summary
                  : (tool.isNotEmpty ? tool : e.kindLabel),
              detail: toolPreviewFromAudit(e.detailsJson),
              path: toolPathFor(tool, args),
              risk: toolRiskFor(tool),
              status: ok ? AgentToolStatus.completed : AgentToolStatus.failed,
            ),
          );
          steps.add(
            AgentTaskNode(
              id: e.id,
              title: stepTitleFor(tool, args, e.summary),
              status: ok ? AgentTaskStatus.completed : AgentTaskStatus.failed,
            ),
          );
          if (ok) _recordChange(changes, tool, args);
        }
        break;

      case 'execution_paused':
        {
          final v = _variant(e.detailsJson, 'ExecutionPaused');
          final tool = _str(v?['tool_name']);
          final args = _args(v);
          pausedAt = activity.length;
          activity.add(
            AgentToolActivity(
              id: e.id,
              kind: toolKindFor(tool),
              summary: e.summary.isNotEmpty ? e.summary : 'Onay bekliyor: $tool',
              path: toolPathFor(tool, args),
              risk: toolRiskFor(tool),
              status: AgentToolStatus.pending,
            ),
          );
          steps.add(
            AgentTaskNode(
              id: e.id,
              title: '${stepTitleFor(tool, args, e.summary)} — onay bekliyor',
              status: AgentTaskStatus.running,
            ),
          );
        }
        break;

      case 'execution_resumed':
        {
          final i = pausedAt;
          if (i != null && i < activity.length) {
            activity.removeAt(i);
            steps.removeAt(i);
          }
          pausedAt = null;
        }
        break;

      case 'approval_denied':
        {
          final i = pausedAt;
          if (i != null && i < activity.length) {
            final a = activity[i];
            activity[i] = AgentToolActivity(
              id: a.id,
              kind: a.kind,
              summary: a.summary,
              detail: 'Kullanıcı reddetti',
              path: a.path,
              risk: a.risk,
              status: AgentToolStatus.failed,
            );
            final s = steps[i];
            steps[i] = AgentTaskNode(
              id: s.id,
              title: s.title.replaceAll(' — onay bekliyor', ' — reddedildi'),
              status: AgentTaskStatus.failed,
            );
          }
          pausedAt = null;
        }
        break;

      default:
        break;
    }
  }

  return AgentAuditProjection(
    activity: activity,
    steps: steps,
    changes: [
      for (final entry in changes.entries)
        AgentChangeEntry(path: entry.key, kind: entry.value),
    ],
    summary: summary,
  );
}

/// Oturum durumuna göre görünür plan: gerçek adımlar + canlı/başarısız son satır.
/// Adım yoksa duruma uygun tek satır (cevap-only görevler dahil).
List<AgentTaskNode> buildPlanTasks(List<AgentTaskNode> steps, String status) {
  final live = status == 'running' || status == 'starting';
  if (steps.isEmpty) {
    switch (status) {
      case 'completed':
        return const [
          AgentTaskNode(
            id: 'answer',
            title: 'Cevap hazırlandı',
            status: AgentTaskStatus.completed,
          ),
        ];
      case 'failed':
      case 'denied':
        return const [
          AgentTaskNode(
            id: 'plan',
            title: 'Görev başarısız',
            status: AgentTaskStatus.failed,
          ),
        ];
      case 'cancelled':
        return const [
          AgentTaskNode(
            id: 'plan',
            title: 'Görev iptal edildi',
            status: AgentTaskStatus.skipped,
          ),
        ];
      default:
        return const [
          AgentTaskNode(
            id: 'plan',
            title: 'Plan hazırlanıyor',
            status: AgentTaskStatus.running,
          ),
        ];
    }
  }
  final out = List<AgentTaskNode>.of(steps);
  if (live) {
    out.add(
      const AgentTaskNode(
        id: 'next',
        title: 'Sonraki adım planlanıyor',
        status: AgentTaskStatus.running,
      ),
    );
  } else if ((status == 'failed' || status == 'denied') &&
      out.last.status != AgentTaskStatus.failed) {
    out.add(
      const AgentTaskNode(
        id: 'failed',
        title: 'Görev başarısız',
        status: AgentTaskStatus.failed,
      ),
    );
  }
  return out;
}

// ── Araç sınıflandırması ─────────────────────────────────────────────────

AgentToolKind toolKindFor(String tool) {
  if (tool == 'terminal') return AgentToolKind.terminal;
  if (tool.startsWith('workspace_git_')) return AgentToolKind.git;
  if (tool == 'workspace_search' || tool == 'workspace_find_symbols') {
    return AgentToolKind.search;
  }
  if (tool.startsWith('workspace_')) return AgentToolKind.file;
  return AgentToolKind.workspace;
}

/// İlk argümanı bir DOSYA YOLU olan araçlar.
const Set<String> _pathFirstTools = {
  'workspace_read',
  'workspace_list',
  'workspace_file_metadata',
  'workspace_file_symbols',
  'workspace_git_blame',
  'workspace_create_file',
  'workspace_create_directory',
  'workspace_write',
  'workspace_patch',
  'workspace_apply_text_edits',
  'workspace_delete',
  'workspace_rename',
  'workspace_git_stage',
  'workspace_git_unstage',
};

String? toolPathFor(String tool, List<String> args) {
  if (!_pathFirstTools.contains(tool) || args.isEmpty) return null;
  final p = args.first.trim();
  return p.isEmpty ? null : p;
}

/// Rust'taki araç riskinin yazma/silme kısmı (yalnızca yıkıcı olanlar etiketlenir;
/// bilinmeyen/okuma araçları 'low' → arayüz etiketi gizler).
String toolRiskFor(String tool) {
  switch (tool) {
    case 'workspace_delete':
    case 'workspace_rename':
    case 'workflow_run':
      return 'high';
    case 'workspace_write':
    case 'workspace_patch':
    case 'workspace_apply_text_edits':
    case 'workspace_create_file':
    case 'workspace_create_directory':
    case 'workspace_git_stage':
    case 'workspace_git_unstage':
    case 'workspace_git_commit':
      return 'medium';
    default:
      return 'low';
  }
}

String _clip(String s, int max) =>
    s.length <= max ? s : '${s.substring(0, max)}…';

/// Plan satırı için kısa, okunur başlık.
String stepTitleFor(String tool, List<String> args, String fallbackSummary) {
  String a(int i) => i < args.length ? args[i] : '';
  String t;
  switch (tool) {
    case 'workspace_read':
      t = 'Oku: ${a(0)}';
      break;
    case 'workspace_list':
      t = 'Listele: ${a(0)}';
      break;
    case 'workspace_search':
      t = 'Ara: ${a(0)}';
      break;
    case 'workspace_find_symbols':
      t = 'Sembol ara: ${a(0)}';
      break;
    case 'workspace_write':
      t = 'Yaz: ${a(0)}';
      break;
    case 'workspace_patch':
    case 'workspace_apply_text_edits':
      t = 'Düzenle: ${a(0)}';
      break;
    case 'workspace_create_file':
      t = 'Dosya oluştur: ${a(0)}';
      break;
    case 'workspace_create_directory':
      t = 'Klasör oluştur: ${a(0)}';
      break;
    case 'workspace_delete':
      t = 'Sil: ${a(0)}';
      break;
    case 'workspace_rename':
      t = 'Taşı: ${a(0)} → ${a(1)}';
      break;
    case 'workspace_git_status':
      t = 'Git durumu';
      break;
    case 'workspace_git_diff':
      t = 'Git diff';
      break;
    case 'workspace_git_log':
      t = 'Git geçmişi';
      break;
    case 'workspace_git_stage':
      t = 'Git stage: ${a(0)}';
      break;
    case 'workspace_git_unstage':
      t = 'Git unstage: ${a(0)}';
      break;
    case 'workspace_git_commit':
      t = 'Commit: ${a(0)}';
      break;
    case 'workflow_run':
      t = 'Workflow başlat: ${a(0)}';
      break;
    case 'workflow_status':
      t = 'Workflow durumu';
      break;
    case 'terminal':
      t = '\$ ${args.join(' ')}';
      break;
    default:
      t = fallbackSummary.isNotEmpty
          ? fallbackSummary
          : (tool.isNotEmpty ? tool : 'Adım');
  }
  return _clip(t.trim(), 80);
}

// ── Dosya değişiklikleri ─────────────────────────────────────────────────

/// Başarılı bir yazma aracından değişiklik kaydı çıkarır (okuma araçları yok sayılır).
/// Kurallar: oluşturulup silinen dosya listeden düşer; oluşturulup düzenlenen 'A' kalır.
void _recordChange(Map<String, String> m, String tool, List<String> args) {
  final p = args.isEmpty ? '' : args.first.trim();
  switch (tool) {
    case 'workspace_write':
    case 'workspace_patch':
    case 'workspace_apply_text_edits':
      if (p.isEmpty) return;
      m[p] = m[p] == 'A' ? 'A' : 'M';
      break;
    case 'workspace_create_file':
    case 'workspace_create_directory':
      if (p.isEmpty) return;
      m[p] = m[p] == 'D' ? 'M' : 'A';
      break;
    case 'workspace_delete':
      if (p.isEmpty) return;
      if (m[p] == 'A') {
        m.remove(p);
      } else {
        m[p] = 'D';
      }
      break;
    case 'workspace_rename':
      final to = args.length > 1 ? args[1].trim() : '';
      if (p.isEmpty || to.isEmpty) return;
      if (m[p] == 'A') {
        m.remove(p);
      } else {
        m[p] = 'D';
      }
      m[to] = 'A';
      break;
    default:
      break;
  }
}

// ── JSON yardımcıları ────────────────────────────────────────────────────

/// `{"Varyant": {...}}` biçimli (serde dış etiketli) detaydan varyant gövdesi.
Map<String, dynamic>? _variant(String detailsJson, String name) {
  try {
    final decoded = jsonDecode(detailsJson);
    if (decoded is Map<String, dynamic>) {
      final v = decoded[name];
      if (v is Map<String, dynamic>) return v;
    }
  } catch (_) {
    // Bozuk detay: çağıran null'a göre güvenli varsayılan kullanır.
  }
  return null;
}

String _str(Object? v) => v is String ? v : '';

List<String> _args(Map<String, dynamic>? v) {
  final raw = v?['arguments'];
  if (raw is List) {
    return [for (final e in raw) e.toString()];
  }
  return const <String>[];
}
