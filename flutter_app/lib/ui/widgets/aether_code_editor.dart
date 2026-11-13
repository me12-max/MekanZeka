import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/re_highlight.dart';

import '../../editor/editor_actions.dart';
import '../../editor/editor_capabilities.dart';
import '../../editor/editor_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../state/editor_state.dart';
import '../../state/problem_navigation.dart';
import '../design/aether_theme.dart';
import '../shell/responsive.dart';
import 'problem_squiggles.dart';

part 'aether_code_editor_indicator.dart';
part 'aether_code_editor_autocomplete.dart';
part 'aether_code_editor_find.dart';
part 'aether_code_editor_models.dart';

/// Line-level git / diff state for the gutter.
enum DiffLineKind { none, added, deleted, modified }

/// Kenar çubuğunda sorunlu satır işareti (hata kırmızı, uyarı sarı nokta).
enum ProblemLineKind { warning, error }

/// Professional embedded code editor for AetherOS workbench.
///
/// Single surface for mobile and desktop. Platform differences are expressed
/// through [EditorCapabilities] — not forked widget trees.
///
/// Features (Monaco-class, pure Flutter):
/// - Syntax highlighting
/// - Line numbers + code folding
/// - Find / replace (touch-friendly on compact layouts)
/// - Autocomplete (language keywords + common APIs)
/// - Multi-cursor (desktop / keyboard power-user only)
/// - Diff gutter (added / deleted / modified)
class AetherCodeEditor extends StatefulWidget {
  const AetherCodeEditor({
    super.key,
    required this.controller,
    this.onSave,
    this.onDirtyChanged,
    this.readOnly,
    this.showLineNumbers,
    this.wordWrap,
    this.fontSize,
    this.diffLines,
    this.problemLines,
    this.onProblemLineTap,
    this.problemSquiggles,
    this.enableAutocomplete = true,
    this.enableMultiCursor,
    this.capabilities,
  });

  final EditorController controller;
  final Future<void> Function(String path)? onSave;
  final VoidCallback? onDirtyChanged;
  final bool? readOnly;

  /// Override. When null, follows [EditorCapabilities.showLineNumbersDefault].
  final bool? showLineNumbers;

  /// Override. When null, follows [EditorCapabilities.wordWrapDefault].
  final bool? wordWrap;

  /// Override body font size. When null, uses theme code style.
  final double? fontSize;

  /// Optional per-line diff markers. Key = 0-based line index.
  final Map<int, DiffLineKind>? diffLines;

  /// Optional per-line problem markers. Key = 0-based line index.
  final Map<int, ProblemLineKind>? problemLines;

  /// Gutter'daki sorun noktasına dokunma (0 tabanlı satır).
  final ValueChanged<int>? onProblemLineTap;

  /// Satır içi dalgalı alt çizgiler. Key = 0 tabanlı satır dizini.
  final Map<int, List<ProblemSquiggle>>? problemSquiggles;

  final bool enableAutocomplete;

  /// Explicit multi-cursor override. When null, follows capabilities.
  final bool? enableMultiCursor;

  /// Explicit capabilities. When null, resolved from layout mode + platform.
  final EditorCapabilities? capabilities;

  @override
  State<AetherCodeEditor> createState() => _AetherCodeEditorState();
}

class _AetherCodeEditorState extends State<AetherCodeEditor> {
  late CodeLineEditingController _codeController;
  late CodeFindController _findController;
  late CodeScrollController _scrollController;
  bool _syncing = false;

  /// `spanBuilder` bunu okur; değişince [didUpdateWidget] yeniden çizdirir.
  Map<int, List<ProblemSquiggle>> _squiggles = const {};

  /// Yazım → belge aktarımı gecikmesi. Her tuşta `CodeLineEditingController.text`
  /// (tüm satırları birleştirir) + tüm uygulama durumunu yeniden çizmek büyük
  /// dosyalarda telefonda takılır; kısa debounce ile toplu aktarılır.
  static const _syncDelay = Duration(milliseconds: 120);
  Timer? _syncTimer;

  EditorCapabilities get _caps {
    if (widget.capabilities != null) return widget.capabilities!;
    // Safe outside build: layoutModeOf only reads MediaQuery.
    return EditorCapabilities.resolve(formFactor: layoutModeOf(context).name);
  }

  bool get _multiCursorOn =>
      widget.enableMultiCursor ?? _caps.multiCursor;

  bool get _showLineNumbers =>
      widget.showLineNumbers ?? _caps.showLineNumbersDefault;

  bool get _wordWrap => widget.wordWrap ?? _caps.wordWrapDefault;

  /// Extra cursors as (lineIndex, columnOffset). Primary is controller.selection.
  final List<_CursorPos> _extraCursors = [];

  bool get _isReadOnly =>
      widget.readOnly ?? widget.controller.document.isReadonly;

  @override
  void initState() {
    super.initState();
    _squiggles = widget.problemSquiggles ?? const {};
    _codeController = CodeLineEditingController(
      codeLines: CodeLines.fromText(widget.controller.document.content),
      spanBuilder: _squiggleSpan,
    );
    _findController = CodeFindController(_codeController);
    _scrollController = CodeScrollController();
    _codeController.addListener(_onCodeChanged);
    _attachHooks(widget.controller);
  }

  TextSpan _squiggleSpan({
    required BuildContext context,
    required int index,
    required CodeLine codeLine,
    required TextSpan textSpan,
    required TextStyle style,
  }) {
    final sq = _squiggles[index];
    return sq == null ? textSpan : applySquiggles(textSpan, sq);
  }

  void _attachHooks(EditorController c) {
    c.flushHook = _flush;
    c.undoHook = _undoHook;
    c.redoHook = _redoHook;
    c.revealHook = _reveal;
    c.insertHook = _insertText;
    c.actionHook = _runAction;
    c.cursorHook = () => (
          line: _codeController.selection.extentIndex,
          column: _codeController.selection.extentOffset,
        );
  }

  void _detachHooks(EditorController c) {
    if (c.flushHook == _flush) c.flushHook = null;
    if (c.undoHook == _undoHook) c.undoHook = null;
    if (c.redoHook == _redoHook) c.redoHook = null;
    if (c.insertHook == _insertText) c.insertHook = null;
    if (c.actionHook == _runAction) c.actionHook = null;
    if (c.revealHook == _reveal) {
      c.revealHook = null;
      c.cursorHook = null;
    }
  }

  /// Mobil aksesuar çubuğu: imlece metin ekler (salt okunurda yok sayılır).
  void _insertText(String text) {
    if (_isReadOnly || text.isEmpty) return;
    _codeController.replaceSelection(text);
  }

  /// [EditorAction] uygular. false → yapılamadı (ör. salt okunur belgede düzenleme).
  bool _runAction(EditorAction action) {
    final edits = action == EditorAction.indent ||
        action == EditorAction.outdent ||
        action == EditorAction.undo ||
        action == EditorAction.redo;
    if (edits && _isReadOnly) return false;
    switch (action) {
      case EditorAction.indent:
        _codeController.applyIndent();
      case EditorAction.outdent:
        _codeController.applyOutdent();
      case EditorAction.selectAll:
        _codeController.selectAll();
      case EditorAction.moveLeft:
        _codeController.moveCursor(AxisDirection.left);
      case EditorAction.moveRight:
        _codeController.moveCursor(AxisDirection.right);
      case EditorAction.moveUp:
        _codeController.moveCursor(AxisDirection.up);
      case EditorAction.moveDown:
        _codeController.moveCursor(AxisDirection.down);
      case EditorAction.lineStart:
        _codeController.moveCursorToLineStart();
      case EditorAction.lineEnd:
        _codeController.moveCursorToLineEnd();
      case EditorAction.undo:
        return _undoHook();
      case EditorAction.redo:
        return _redoHook();
      case EditorAction.find:
        _findController.findMode();
      case EditorAction.hideKeyboard:
        FocusManager.instance.primaryFocus?.unfocus();
    }
    return true;
  }

  void _reveal(int line, int column) {
    final max = _codeController.codeLines.length - 1;
    if (max < 0) return;
    final index = line.clamp(0, max);
    final len = _codeController.codeLines[index].text.length;
    _codeController.selection = CodeLineSelection.collapsed(
      index: index,
      offset: column.clamp(0, len),
    );
    try {
      // re_editor sürümüne göre adı değişebilir; yoksa yalnızca imleç taşınır.
      (_codeController as dynamic).makeCursorCenterIfInvisible();
    } catch (_) {
      // Bilinçli: yöntem bu re_editor sürümünde yoksa (NoSuchMethodError)
      // yalnızca imleç taşınır; ek bir işlem gerekmez.
    }
  }

  @override
  void didUpdateWidget(covariant AetherCodeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pathChanged = oldWidget.controller.path != widget.controller.path;
    if (!identical(oldWidget.controller, widget.controller)) {
      // Bekleyen yazım ESKİ belgeye aittir; yenisine karışmasın.
      _flushTo(oldWidget.controller, notify: false);
      _detachHooks(oldWidget.controller);
      _attachHooks(widget.controller);
    } else if (_syncTimer?.isActive ?? false) {
      // Kullanıcının henüz belgeye aktarılmamış yazımı "dış değişiklik" diye
      // ezilmesin (belge temiz görünür ama editör metni yeni olabilir).
      _flushQuiet();
    }
    final nextSquiggles = widget.problemSquiggles ?? const {};
    if (!squigglesEqual(_squiggles, nextSquiggles)) {
      _squiggles = nextSquiggles;
      // Paragraf önbelleği span'a göre tutulur; yeni tanılar için yeniden çiz.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _codeController.forceRepaint();
      });
    }
    final contentChangedExternally = !widget.controller.isDirty &&
        _codeController.text != widget.controller.document.content;

    if (pathChanged || contentChangedExternally) {
      _extraCursors.clear();
      _syncFromDocument();
    }
  }

  void _syncFromDocument() {
    _syncing = true;
    final text = widget.controller.document.content;
    if (_codeController.text != text) {
      _codeController.text = text;
    }
    _syncing = false;
  }

  void _onCodeChanged() {
    if (_syncing) return;
    _syncTimer?.cancel();
    _syncTimer = Timer(_syncDelay, _flush);
  }

  /// Editör metnini belgeye aktarır. Geri-al geçmişini editörün kendisi tutar
  /// (`recordHistory: false`): tuş başına tam metin kopyası biriktirmek bellek
  /// şişirirdi. Kirli durumu yalnızca DEĞİŞTİĞİNDE bildirir (her tuşta tüm
  /// uygulama durumunu yeniden çizme).
  void _flush() => _flushTo(widget.controller);

  /// Yapı (build) / dispose sırasında çağrılır: üst durumu setState ile
  /// tetiklemek bu aşamalarda hata verir, bu yüzden bildirim yapmaz.
  void _flushQuiet() => _flushTo(widget.controller, notify: false);

  void _flushTo(EditorController target, {bool notify = true}) {
    _syncTimer?.cancel();
    _syncTimer = null;
    final value = _codeController.text;
    if (value == target.document.content) return;
    final before = target.isDirty;
    target.setContent(value, recordHistory: false);
    if (notify && before != target.isDirty) widget.onDirtyChanged?.call();
  }

  bool _undoHook() {
    if (!_codeController.canUndo) return false;
    _codeController.undo();
    if (mounted && _extraCursors.isNotEmpty) {
      setState(_extraCursors.clear);
    }
    return true;
  }

  bool _redoHook() {
    if (!_codeController.canRedo) return false;
    _codeController.redo();
    if (mounted && _extraCursors.isNotEmpty) {
      setState(_extraCursors.clear);
    }
    return true;
  }

  @override
  void dispose() {
    // Kapanırken bekleyen yazımı kaybetme (sekme kapatma/yeniden çizim).
    _flushQuiet();
    _detachHooks(widget.controller);
    _codeController.removeListener(_onCodeChanged);
    _codeController.dispose();
    _findController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ── Language ────────────────────────────────────────────────────────────

  (String langId, Mode mode)? _resolveLanguage() {
    final id = widget.controller.document.languageId?.toLowerCase().trim();
    final name = widget.controller.document.fileName.toLowerCase();
    final ext = name.contains('.') ? name.split('.').last : '';
    // `languageIdFor` bilmediği her şey için 'plaintext' döner; bu, uzantıdan
    // çıkarılabilecek dili (py, js, sh…) gölgelemesin.
    final byId = (id == null || id.isEmpty || id == 'plaintext' || id == 'text')
        ? null
        : _languageFor(id);
    return byId ?? _languageFor(ext);
  }

  (String langId, Mode mode)? _languageFor(String key) {
    switch (key) {
      case 'dart':
        return ('dart', langDart);
      case 'js':
      case 'javascript':
      case 'mjs':
      case 'cjs':
        return ('javascript', langJavascript);
      case 'ts':
      case 'tsx':
      case 'typescript':
        return ('typescript', langTypescript);
      case 'json':
        return ('json', langJson);
      case 'py':
      case 'python':
        return ('python', langPython);
      case 'rs':
      case 'rust':
        return ('rust', langRust);
      case 'yaml':
      case 'yml':
        return ('yaml', langYaml);
      case 'md':
      case 'markdown':
        return ('markdown', langMarkdown);
      case 'xml':
      case 'html':
      case 'htm':
      case 'svg':
        return ('xml', langXml);
      case 'css':
      case 'scss':
        return ('css', langCss);
      case 'sh':
      case 'bash':
      case 'zsh':
      case 'shell':
        return ('bash', langBash);
      case 'sql':
        return ('sql', langSql);
      case 'go':
        return ('go', langGo);
      default:
        return null;
    }
  }

  CodeHighlightTheme? _buildHighlightTheme(Brightness brightness) {
    final resolved = _resolveLanguage();
    if (resolved == null) return null;
    final (langId, mode) = resolved;
    return CodeHighlightTheme(
      languages: {langId: CodeHighlightThemeMode(mode: mode)},
      theme: brightness == Brightness.dark
          ? AetherSyntax.dark
          : AetherSyntax.light,
    );
  }

  Mode? _languageMode() => _resolveLanguage()?.$2;

    // ── Multi-cursor ────────────────────────────────────────────────────────

  _CursorPos get _primaryCursor {
    final sel = _codeController.selection;
    return _CursorPos(
      line: sel.extentIndex,
      column: sel.extentOffset,
    );
  }

  void _addCursorAbove() {
    if (!_multiCursorOn || _isReadOnly) return;
    final p = _primaryCursor;
    if (p.line <= 0) return;
    final target = _CursorPos(line: p.line - 1, column: p.column);
    if (!_extraCursors.any((c) => c.line == target.line) &&
        target.line != p.line) {
      setState(() => _extraCursors.add(target));
    }
  }

  void _addCursorBelow() {
    if (!_multiCursorOn || _isReadOnly) return;
    final p = _primaryCursor;
    final maxLine = _codeController.codeLines.length - 1;
    if (p.line >= maxLine) return;
    final target = _CursorPos(line: p.line + 1, column: p.column);
    if (!_extraCursors.any((c) => c.line == target.line) &&
        target.line != p.line) {
      setState(() => _extraCursors.add(target));
    }
  }

  void _clearExtraCursors() {
    if (_extraCursors.isEmpty) return;
    setState(() => _extraCursors.clear());
  }

  /// Insert [text] at every cursor (primary + extras), bottom-up so offsets stay valid.
  void _insertAtAllCursors(String text) {
    if (_isReadOnly || text.isEmpty) return;
    final all = <_CursorPos>[_primaryCursor, ..._extraCursors]
      ..sort((a, b) {
        if (a.line != b.line) return b.line.compareTo(a.line);
        return b.column.compareTo(a.column);
      });

    _syncing = true;
    var content = _codeController.text;
    final lines = content.split('\n');

    for (final c in all) {
      if (c.line < 0 || c.line >= lines.length) continue;
      final line = lines[c.line];
      final col = c.column.clamp(0, line.length);
      lines[c.line] = line.substring(0, col) + text + line.substring(col);
    }

    content = lines.join('\n');
    _codeController.text = content;
    _syncing = false;

    // Advance all cursors by text length
    final delta = text.length;
    for (var i = 0; i < _extraCursors.length; i++) {
      final c = _extraCursors[i];
      _extraCursors[i] = _CursorPos(line: c.line, column: c.column + delta);
    }
    final p = _primaryCursor;
    _codeController.selection = CodeLineSelection.collapsed(
      index: p.line,
      offset: p.column + delta,
    );

    _flush();
    setState(() {});
  }


  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final tokens = AetherThemeTokens.of(context);
    final brightness = Theme.of(context).brightness;

    final style = CodeEditorStyle(
      fontSize: widget.fontSize ??
          AetherTypography.code.fontSize ??
          EditorPreferences.defaultFontSize,
      fontFamily: AetherTypography.code.fontFamily ?? 'monospace',
      fontHeight: 1.55,
      textColor: tokens.textPrimary,
      backgroundColor: tokens.editor,
      selectionColor: AetherEditor.selection,
      highlightColor: AetherEditor.findMatch,
      cursorColor: AetherEditor.cursor,
      cursorWidth: 2,
      cursorLineColor: AetherEditor.currentLine,
      chunkIndicatorColor: AetherEditor.indentGuide,
      codeTheme: _buildHighlightTheme(brightness),
    );

    final caps = _caps;
    final padding = EdgeInsets.only(
      top: caps.compactChrome ? 6 : 8,
      bottom: caps.compactChrome ? 6 : 8,
      right: 8,
    );

    Widget editor = CodeEditor(
      controller: _codeController,
      scrollController: _scrollController,
      findController: _findController,
      style: style,
      readOnly: _isReadOnly,
      wordWrap: _wordWrap,
      padding: padding,
      // Satır numaraları kapalıyken bile agent diff şeridi gösterilebilsin
      // (mobilde varsayılan: numara yok). Şerit yoksa gösterge hiç kurulmaz.
      indicatorBuilder: (_showLineNumbers ||
              (widget.diffLines?.isNotEmpty ?? false) ||
              (widget.problemLines?.isNotEmpty ?? false))
          ? (context, editingController, chunkController, notifier) {
              return _AetherIndicator(
                editingController: editingController,
                chunkController: chunkController,
                notifier: notifier,
                diffLines: widget.diffLines,
                problemLines: widget.problemLines,
                onProblemLineTap: widget.onProblemLineTap,
                extraCursors: _extraCursors,
                showNumbers: _showLineNumbers,
              );
            }
          : null,
      findBuilder: (context, findController, readOnly) {
        return _AetherFindPanel(
          controller: findController,
          readOnly: readOnly,
          capabilities: caps,
        );
      },
      chunkAnalyzer: const DefaultCodeChunkAnalyzer(),
    );

    if (widget.enableAutocomplete && !_isReadOnly) {
      editor = CodeAutocomplete(
        viewBuilder: _buildAutocompleteView,
        promptsBuilder: DefaultCodeAutocompletePromptsBuilder(
          language: _languageMode(),
          directPrompts: _directPromptsForLanguage(),
        ),
        child: editor,
      );
    }

    // Full shortcut set only when keyboard power-user is expected.
    // On mobile we still allow save/find via the shell; we avoid registering
    // multi-cursor and heavy interceptors that fight the soft keyboard.
    final bindings = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
      const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _save,
      const SingleActivator(LogicalKeyboardKey.keyF, control: true): _openFind,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _openFind,
      if (caps.keyboardPowerUser) ...{
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true):
            _redo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            _redo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): _redo,
        const SingleActivator(LogicalKeyboardKey.keyH, control: true):
            _openFindReplace,
        const SingleActivator(LogicalKeyboardKey.keyH, meta: true):
            _openFindReplace,
      },
      if (_multiCursorOn) ...{
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true):
            _addCursorAbove,
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true):
            _addCursorBelow,
        const SingleActivator(LogicalKeyboardKey.escape): _clearExtraCursors,
      },
    };

    return CallbackShortcuts(
      bindings: bindings,
      child: Focus(
        onKeyEvent: (node, event) {
          // Multi-cursor text input only on keyboard power-user platforms.
          // Never intercept on touch-primary — protects the system IME.
          if (!_multiCursorOn ||
              _extraCursors.isEmpty ||
              event is! KeyDownEvent ||
              _isReadOnly) {
            return KeyEventResult.ignored;
          }
          final ch = event.character;
          if (ch != null &&
              ch.isNotEmpty &&
              !HardwareKeyboard.instance.isControlPressed &&
              !HardwareKeyboard.instance.isMetaPressed &&
              !HardwareKeyboard.instance.isAltPressed) {
            if (ch == '\n' || ch == '\r') {
              _insertAtAllCursors('\n');
            } else if (ch.codeUnitAt(0) >= 32) {
              _insertAtAllCursors(ch);
            }
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.backspace) {
            _deleteAtAllCursors();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Stack(
          children: [
            Container(color: tokens.editor, child: editor),
            if (_extraCursors.isNotEmpty)
              Positioned(
                top: 6,
                right: 12,
                child: _MultiCursorBadge(count: _extraCursors.length + 1),
              ),
          ],
        ),
      ),
    );
  }

  void _deleteAtAllCursors() {
    if (_isReadOnly) return;
    final all = <_CursorPos>[_primaryCursor, ..._extraCursors]
      ..sort((a, b) {
        if (a.line != b.line) return b.line.compareTo(a.line);
        return b.column.compareTo(a.column);
      });

    _syncing = true;
    final lines = _codeController.text.split('\n');

    for (final c in all) {
      if (c.line < 0 || c.line >= lines.length) continue;
      final line = lines[c.line];
      if (c.column > 0 && c.column <= line.length) {
        lines[c.line] =
            line.substring(0, c.column - 1) + line.substring(c.column);
      }
    }

    final content = lines.join('\n');
    _codeController.text = content;
    _syncing = false;

    for (var i = 0; i < _extraCursors.length; i++) {
      final c = _extraCursors[i];
      _extraCursors[i] =
          _CursorPos(line: c.line, column: (c.column - 1).clamp(0, 1 << 20));
    }
    final p = _primaryCursor;
    _codeController.selection = CodeLineSelection.collapsed(
      index: p.line,
      offset: (p.column - 1).clamp(0, 1 << 20),
    );

    _flush();
    setState(() {});
  }

  // ── Autocomplete view ───────────────────────────────────────────────────

  PreferredSizeWidget _buildAutocompleteView(
    BuildContext context,
    ValueNotifier<CodeAutocompleteEditingValue> notifier,
    ValueChanged<CodeAutocompleteResult> onSelected,
  ) {
    return _AutocompleteOverlay(
      notifier: notifier,
      onSelected: onSelected,
    );
  }

  List<CodePrompt> _directPromptsForLanguage() {
    final id = _resolveLanguage()?.$1;
    switch (id) {
      case 'dart':
        return const [
          CodeKeywordPrompt(word: 'async'),
          CodeKeywordPrompt(word: 'await'),
          CodeKeywordPrompt(word: 'yield'),
          CodeKeywordPrompt(word: 'late'),
          CodeKeywordPrompt(word: 'required'),
          CodeKeywordPrompt(word: 'override'),
          CodeFieldPrompt(word: 'context', type: 'BuildContext'),
          CodeFieldPrompt(word: 'mounted', type: 'bool'),
          CodeFunctionPrompt(
            word: 'setState',
            type: 'void',
            parameters: {'fn': 'VoidCallback'},
          ),
          CodeFunctionPrompt(
            word: 'print',
            type: 'void',
            parameters: {'object': 'Object?'},
          ),
        ];
      case 'python':
        return const [
          CodeKeywordPrompt(word: 'def'),
          CodeKeywordPrompt(word: 'async'),
          CodeKeywordPrompt(word: 'await'),
          CodeKeywordPrompt(word: 'yield'),
          CodeKeywordPrompt(word: 'lambda'),
          CodeFunctionPrompt(
            word: 'print',
            type: 'None',
            parameters: {'*args': 'Any'},
          ),
          CodeFunctionPrompt(
            word: 'len',
            type: 'int',
            parameters: {'obj': 'Sized'},
          ),
        ];
      case 'rust':
        return const [
          CodeKeywordPrompt(word: 'async'),
          CodeKeywordPrompt(word: 'await'),
          CodeKeywordPrompt(word: 'mut'),
          CodeKeywordPrompt(word: 'pub'),
          CodeKeywordPrompt(word: 'impl'),
          CodeKeywordPrompt(word: 'trait'),
          CodeFunctionPrompt(
            word: 'println',
            type: '()',
            parameters: {'args': '&str'},
          ),
        ];
      case 'javascript':
      case 'typescript':
        return const [
          CodeKeywordPrompt(word: 'async'),
          CodeKeywordPrompt(word: 'await'),
          CodeKeywordPrompt(word: 'const'),
          CodeKeywordPrompt(word: 'let'),
          CodeKeywordPrompt(word: 'export'),
          CodeKeywordPrompt(word: 'import'),
          CodeFunctionPrompt(
            word: 'console.log',
            type: 'void',
            parameters: {'...data': 'any'},
          ),
        ];
      default:
        return const [];
    }
  }

  void _save() {
    if (_isReadOnly) return;
    _flush();
    widget.onSave?.call(widget.controller.path);
  }

  void _undo() => _undoHook();
  void _redo() => _redoHook();

  void _openFind() => _findController.findMode();
  void _openFindReplace() => _findController.replaceMode();
}

