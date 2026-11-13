import 'editor_actions.dart';
import '../core/app_log.dart';
import 'editor_document.dart';

/// Controls a single open document: edits, selection, undo/redo, dirty state.
///
/// UI must never write [EditorDocument.content] directly — all mutations go
/// through this controller so undo/dirty/version stay consistent.
class EditorController {
  EditorController(this.document)
      : selection = const EditorSelection(
          anchor: EditorPosition(line: 0, column: 0),
          active: EditorPosition(line: 0, column: 0),
        );

  final EditorDocument document;
  EditorSelection selection;

  final List<_HistoryEntry> _undoStack = [];
  final List<_HistoryEntry> _redoStack = [];

  bool get isDirty => document.isDirty;
  String get path => document.path;

  // ── Editör widget'ı bağlantıları ─────────────────────────────────────────
  // Gerçek editör (re_editor) kendi geri-al geçmişini tutar ve yazdıklarını
  // belgeye kısa gecikmeyle (debounce) aktarır. Widget burada kendini kaydeder:
  //  * [flushHook]: bekleyen yazımı belgeye hemen yazar (kaydetmeden önce şart).
  //  * [undoHook]/[redoHook]: komut paleti `editor.undo` editörün kendi geçmişine gider.
  // Bağlı widget yoksa (testler, başsız kullanım) yerleşik yığın kullanılır.
  bool Function()? undoHook;
  bool Function()? redoHook;
  void Function()? flushHook;

  /// İmlecin olduğu yere metin ekler (seçim varsa yerine geçer). Mobil aksesuar
  /// çubuğundaki semboller için.
  void Function(String text)? insertHook;

  /// [EditorAction] çalıştırır; yapılamadıysa (salt okunur, bağlı editör yok) false.
  bool Function(EditorAction action)? actionHook;

  /// Bağlı editör yoksa `false` döner.
  bool insertAtCursor(String text) {
    final h = insertHook;
    if (h == null) return false;
    h(text);
    return true;
  }

  bool runAction(EditorAction action) => actionHook?.call(action) ?? false;

  /// (0 tabanlı satır, sütun) konumuna imleci götürür ve görünür kılar.
  void Function(int line, int column)? revealHook;

  /// Bağlı editörün imleci (0 tabanlı satır, sütun). Bileşen bağlayana kadar null.
  ({int line, int column}) Function()? cursorHook;

  /// İmlecin konumu; editör bağlı değilse `null`.
  ({int line, int column})? get cursor => cursorHook?.call();

  /// Bağlı editör yoksa etkisiz.
  void reveal(int line, int column) => revealHook?.call(line, column);

  // ── İçerik dinleyicileri ────────────────────────────────────────────────
  // Belge metni değiştiğinde (yazım, geri al, düzenleme) haber verir; örn.
  // yazarken Problems güncellemesi. Dinleyici hataları editörü etkilemez.
  final List<void Function()> _contentListeners = [];

  void addContentListener(void Function() fn) => _contentListeners.add(fn);

  void removeContentListener(void Function() fn) =>
      _contentListeners.remove(fn);

  void _notifyContent() {
    for (final fn in List<void Function()>.of(_contentListeners)) {
      try {
        fn();
      } catch (e, st) {
        // Bir dinleyicinin hatası diğerlerini engellemesin; ama gizlenmesin.
        AppLog.warn('EditorController: içerik dinleyicisi hata verdi', e, st);
      }
    }
  }

  /// Bekleyen editör yazımını belgeye uygular (yoksa etkisiz).
  void flush() => flushHook?.call();

  void setSelection(EditorSelection sel) {
    selection = sel;
  }

  /// Full-buffer replace (TextField / external load). Records one undo step.
  void setContent(String newContent, {bool recordHistory = true}) {
    if (document.isReadonly) return;
    if (newContent == document.content) return;
    if (recordHistory) {
      _undoStack.add(_HistoryEntry(document.content));
      _redoStack.clear();
    }
    document.content = newContent;
    document.version = '${(int.tryParse(document.version) ?? 0) + 1}';
    _notifyContent();
  }

  void applyEdit(EditorEdit edit) {
    if (document.isReadonly) return;
    final start = edit.range.start.offset.clamp(0, document.content.length);
    final end = edit.range.end.offset.clamp(0, document.content.length);
    final previous = document.content.substring(start, end);
    _undoStack.add(_HistoryEntry(document.content));
    _redoStack.clear();
    document.content = document.content.replaceRange(start, end, edit.text);
    document.version = '${(int.tryParse(document.version) ?? 0) + 1}';
    // keep selection naive
    selection = EditorSelection(
      anchor: edit.range.start,
      active: EditorPosition(
        line: edit.range.start.line,
        column: edit.range.start.column + edit.text.length,
        offset: start + edit.text.length,
      ),
    );
    // silence unused
    previous;
  }

  void insertText(String text) {
    final a = selection.anchor;
    final b = selection.active;
    final range = EditorRange(
      start: a.offset <= b.offset ? a : b,
      end: a.offset <= b.offset ? b : a,
    );
    applyEdit(EditorEdit(range: range, text: text));
  }

  bool undo() {
    final hook = undoHook;
    if (hook != null) return hook();
    if (_undoStack.isEmpty) return false;
    _redoStack.add(_HistoryEntry(document.content));
    final prev = _undoStack.removeLast();
    document.content = prev.content;
    document.version = '${(int.tryParse(document.version) ?? 0) + 1}';
    return true;
  }

  bool redo() {
    final hook = redoHook;
    if (hook != null) return hook();
    if (_redoStack.isEmpty) return false;
    _undoStack.add(_HistoryEntry(document.content));
    final next = _redoStack.removeLast();
    document.content = next.content;
    document.version = '${(int.tryParse(document.version) ?? 0) + 1}';
    return true;
  }

  void markSaved({String? workspaceVersion, String? savedContent}) {
    document.markSaved(
      newWorkspaceVersion: workspaceVersion,
      savedContent: savedContent,
    );
  }

  /// Reload from external content (watcher / conflict reload) — clears dirty.
  void reloadFromExternal(String content, String workspaceVersion) {
    document.reload(content, workspaceVersion);
    _undoStack.clear();
    _redoStack.clear();
  }
}

class _HistoryEntry {
  _HistoryEntry(this.content);
  final String content;
}
