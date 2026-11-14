import '../core/app_log.dart';
import '../editor/editor_controller.dart';
import 'application.dart';
import 'services/lsp_models.dart';

/// Editör imlecindeki sembol için dil sunucusu sorguları (Faz 5d).
/// Kaydedilmemiş metin sunucuya gönderilir; sunucu yoksa sonuç boş/`null`.
extension AetherLspNavigation on AetherApplication {
  ({EditorController c, int line, int column})? _cursorOf(String path) {
    final c = editorSession.controllerFor(path);
    final cur = c?.cursor;
    if (c == null || cur == null) return null;
    return (c: c, line: cur.line, column: cur.column);
  }

  /// İmleç altındaki sembolün bilgisi. `null` → gösterilecek bir şey yok.
  Future<String?> lspHoverAtCursor(String path) async {
    final p = _cursorOf(path);
    if (p == null) return null;
    try {
      final text = await services.workspace
          .lspHover(path, p.c.document.content, p.line + 1, p.column + 1);
      final t = text?.trim();
      return t == null || t.isEmpty ? null : t;
    } catch (e, st) {
      AppLog.fine('LSP hover alınamadı', e, st);
      return null;
    }
  }

  /// İmleç altındaki sembolün tanım konumları (1 tabanlı). Hata → boş.
  Future<List<LspLocation>> lspDefinitionAtCursor(String path) async {
    final p = _cursorOf(path);
    if (p == null) return const [];
    try {
      return await services.workspace.lspDefinition(
          path, p.c.document.content, p.line + 1, p.column + 1);
    } catch (e, st) {
      AppLog.fine('LSP tanıma-git alınamadı', e, st);
      return const [];
    }
  }
}
