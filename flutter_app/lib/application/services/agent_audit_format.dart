import 'dart:convert';

import '../../agent/agent_models.dart';
import '../../core/app_log.dart';
import '../../core/agent_context.dart'
    show kConversationContextMarker, kGithubHintMarker;
import '../../core/wasm_inspect.dart' show kWasmNotesMarker;

/// `ToolInvoked.output.preview` (Rust tarafında kırpılmış + sır-süzgeçli).
/// Başarısız çağrıda `error` metnini döndürür; ilgili değilse `null`.
String? toolPreviewFromAudit(String detailsJson) {
  try {
    final decoded = jsonDecode(detailsJson);
    if (decoded is! Map<String, dynamic>) return null;
    final inv = decoded['ToolInvoked'];
    if (inv is! Map<String, dynamic>) return null;
    final out = inv['output'];
    if (out is Map<String, dynamic>) {
      final p = out['preview'];
      if (p is String && p.isNotEmpty) return p;
    }
    final err = inv['error'];
    return err is String && err.isNotEmpty ? err : null;
  } catch (e, st) {
    AppLog.fine('[agent] audit detayı ayrıştırılamadı', e, st);
    return null;
  }
}

/// Başarıyla biten görevin nihai mesajı: agent'ın özeti varsa o; yoksa (eski
/// kayıtlar / model özet vermediyse) son araç çıktısının önizlemesi etiketlenerek.
String completionNote(List<AgentToolActivity> activity, {String? summary}) {
  // Agent'ın kendi özeti varsa (planlayıcının "done" yanıtı) o nihai cevaptır.
  final own = summary?.trim();
  if (own != null && own.isNotEmpty) return own;
  final withOutput =
      activity.where((a) => (a.detail ?? '').isNotEmpty).toList();
  if (withOutput.isEmpty) return 'Görev tamamlandı.';
  final last = withOutput.last;
  final d = last.detail!;
  final clipped = d.length > 600 ? '${d.substring(0, 600)}…' : d;
  return 'Görev tamamlandı (${activity.length} adım). '
      'Son araç çıktısı (önizleme) — ${last.summary}:\n$clipped';
}

/// Onay kartı metni: gerekçe + NE yapılacağı. Kullanıcı neyi onayladığını
/// görmeden onay vermemeli; gerekçe doluyken içerik gizlenmesin.
///
/// [toolName] verilirse dosya/git/workflow araçları için okunur bir önizleme
/// (yazılacak içerik, bul→değiştir farkı, silinecek yol…) gösterilir; diğer
/// araçlarda (ör. terminal) eskisi gibi `$ komut` satırı.
String approvalDescription(
  String reason,
  List<String> arguments, {
  String toolName = '',
}) {
  final r = reason.trim();
  final preview = approvalPreview(toolName, arguments);
  if (preview != null) {
    return r.isEmpty ? preview : '$r\n\n$preview';
  }
  final cmd = arguments.join(' ').trim();
  if (cmd.isEmpty) return r;
  // Terminal dışı araçlarda argümanlar komut satırı gibi gösterilmez.
  final line = _isNonShellTool(toolName) ? 'Argümanlar: $cmd' : '\$ $cmd';
  if (r.isEmpty) return line;
  return '$r\n\n$line';
}

bool _isNonShellTool(String tool) =>
    tool.startsWith('gh_') ||
    tool.startsWith('task_') ||
    tool.startsWith('log_') ||
    tool == 'wasm_register';

String _clipText(String s, int max) =>
    s.length <= max ? s : '${s.substring(0, max)}…';

/// `prefix` ile başlayan en çok [maxLines] satır; fazlası "… (+N satır)".
String _prefixedLines(String prefix, String text, int maxLines) {
  final lines = text.split('\n');
  final shown = lines.take(maxLines).map((l) => '$prefix${_clipText(l, 120)}');
  final more = lines.length > maxLines
      ? '\n… (+${lines.length - maxLines} satır)'
      : '';
  return '${shown.join('\n')}$more';
}

/// Araç + argümanlardan insan-okur onay önizlemesi; tanınmayan araçta `null`.
/// Saf ve güvenli: bozuk JSON/eksik argümanda `null` döner (çağıran `$ komut`a düşer).
String? approvalPreview(String toolName, List<String> args) {
  String a(int i) => i < args.length ? args[i] : '';
  switch (toolName) {
    case 'workspace_write':
      {
        final content = a(1);
        final lineCount = content.isEmpty ? 0 : content.split('\n').length;
        return 'Dosya yazılacak: ${a(0)} '
            '(${content.length} karakter, $lineCount satır)\n'
            '${_prefixedLines('+ ', content, 12)}';
      }
    case 'workspace_patch':
      {
        try {
          final decoded = jsonDecode(a(1));
          if (decoded is! List) return null;
          final buf = StringBuffer(
            'Dosya düzenlenecek: ${a(0)} (${decoded.length} değişiklik)',
          );
          for (final edit in decoded.take(3)) {
            if (edit is! Map) continue;
            final find = '${edit['find'] ?? ''}';
            final replace = '${edit['replace'] ?? ''}';
            buf.write('\n${_prefixedLines('- ', find, 6)}');
            buf.write('\n${_prefixedLines('+ ', replace, 6)}');
          }
          if (decoded.length > 3) {
            buf.write('\n… (+${decoded.length - 3} değişiklik daha)');
          }
          return buf.toString();
        } catch (_) {
          return null;
        }
      }
    case 'workspace_apply_text_edits':
      return 'Dosya düzenlenecek (LSP düzenlemeleri): ${a(0)}';
    case 'workspace_delete':
      return 'Silinecek: ${a(0)}';
    case 'workspace_rename':
      return 'Taşınacak: ${a(0)} → ${a(1)}';
    case 'workspace_git_stage':
      return 'Git stage: ${a(0)}';
    case 'workspace_git_unstage':
      return 'Git unstage: ${a(0)}';
    case 'workspace_git_commit':
      return 'Commit oluşturulacak:\n${_prefixedLines('', a(0), 8)}';
    case 'workflow_run':
      {
        try {
          final decoded = jsonDecode(a(1));
          if (decoded is! List) return null;
          final names = [
            for (final st in decoded.take(5))
              if (st is Map) '• ${st['name'] ?? st['id'] ?? '?'}',
          ];
          final more = decoded.length > 5
              ? '\n… (+${decoded.length - 5} adım daha)'
              : '';
          final list = names.join('\n');
          return 'Workflow başlatılacak: ${a(0)} (${decoded.length} adım)\n'
              '$list$more';
        } catch (_) {
          return null;
        }
      }
    default:
      return null;
  }
}

// ── Kalıcı çalıştırma geçmişinden oturum geri yükleme ────────────────────

const _attachMarker = 'Attached files (';

/// Rust'a giden objective'i, kullanıcının yazdığı metne ve ek dosya adlarına
/// ayırır (sendMessage objective'i `metin\n\nAttached files (...):\n- ad: yol`
/// biçiminde kurar). Dahili dosya yolları arayüze taşınmaz.
({String text, List<String> attachments}) parseObjective(String objective) {
  // Önceki konuşma bağlamı (sendMessage en sona ekler) kullanıcı içeriği değildir.
  final ctx = objective.indexOf(kConversationContextMarker);
  if (ctx >= 0) objective = objective.substring(0, ctx);
  final gh = objective.indexOf(kGithubHintMarker);
  if (gh >= 0) objective = objective.substring(0, gh);
  // WASM araç notları (sendMessage ekler) kullanıcı içeriği değildir.
  final notes = objective.indexOf(kWasmNotesMarker);
  if (notes >= 0) objective = objective.substring(0, notes);
  final i = objective.indexOf(_attachMarker);
  if (i < 0) return (text: objective.trim(), attachments: const <String>[]);
  final text = objective.substring(0, i).trim();
  final names = <String>[];
  for (final line in objective.substring(i).split('\n').skip(1)) {
    final t = line.trim();
    if (!t.startsWith('- ')) continue;
    var name = t.substring(2);
    final colon = name.lastIndexOf(': ');
    final paren = name.indexOf(' (could not');
    if (colon >= 0) {
      name = name.substring(0, colon);
    } else if (paren >= 0) {
      name = name.substring(0, paren);
    }
    name = name.trim();
    if (name.isNotEmpty) names.add(name);
  }
  return (text: text, attachments: names);
}

/// Kullanıcı balonunda gösterilen metin (sendMessage'taki `display` ile aynı).
String objectiveToDisplay(String objective) {
  final p = parseObjective(objective);
  return [
    if (p.text.isNotEmpty) p.text,
    for (final n in p.attachments) '📎 $n',
  ].join('\n');
}

/// Oturum başlığı (sendMessage'taki kuralın aynısı: en çok 48 karakter).
String sessionTitleFromObjective(String objective) {
  final p = parseObjective(objective);
  final src = p.text.isNotEmpty
      ? p.text
      : (p.attachments.isNotEmpty ? p.attachments.first : 'Mesaj');
  return src.length > 48 ? '${src.substring(0, 48)}…' : src;
}
