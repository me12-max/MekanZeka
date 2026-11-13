// ============================================================
// flutter_app/lib/screens/script_editor_screen.dart
// Sprint 3 — WAT + Workflow JSON editörü
// ============================================================

import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../../../application/service_scope.dart';
import '../../../core/app_error.dart';
import '../../../editor/editor_controller.dart';
import '../../../editor/editor_document.dart';
import '../../workflows/domain/workflow_validator.dart';
import '../../../ui/design/aether_theme.dart';
import '../../../ui/widgets/aether_code_editor.dart';

// ── Şablonlar ─────────────────────────────────────────────

part 'script_templates.dart';
part 'script_editor_widgets.dart';

class ScriptEditorScreen extends StatefulWidget {
  const ScriptEditorScreen({super.key, this.embedded = false});

  /// When true (Workbench sidebar), hide AppBar.
  final bool embedded;
  @override
  State<ScriptEditorScreen> createState() => _ScriptEditorScreenState();
}

class _ScriptEditorScreenState extends State<ScriptEditorScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final EditorController _watEditor;
  late final EditorController _jsonEditor;
  bool _saved = false;
  bool _compiling = false;
  String? _compileError;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() => setState(() {}));
    _watEditor = EditorController(EditorDocument(
      path: 'script.wat',
      content: _watTemplates.first.code,
      languageId: 'wat',
    ));
    _jsonEditor = EditorController(EditorDocument(
      path: 'workflow.json',
      content: _jsonTemplates.first.code,
      languageId: 'json',
    ));
    _loadSaved();
  }

  @override
  void dispose() {
    _tabs.dispose();
    _watEditor.flush();
    _jsonEditor.flush();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final p = await SharedPreferences.getInstance();
    final wat = p.getString(_watKey);
    final json = p.getString(_jsonKey);
    if (!mounted) return;
    if (wat != null) {
      _watEditor.setContent(wat, recordHistory: false);
      _watEditor.markSaved();
    }
    if (json != null) {
      _jsonEditor.setContent(json, recordHistory: false);
      _jsonEditor.markSaved();
    }
  }

  Future<void> _saveJson() async {
    _jsonEditor.flush();
    _watEditor.flush();
    final source = _jsonEditor.document.content.trim();
    if (source.isEmpty) {
      if (mounted) setState(() => _compileError = 'Workflow JSON boş.');
      return;
    }
    final validation = WorkflowValidator.validateJson(source);
    if (!validation.isValid) {
      if (mounted) setState(() => _compileError = validation.errors.join('\n'));
      return;
    }

    final p = await SharedPreferences.getInstance();
    await p.setString(_watKey, _watEditor.document.content);
    await p.setString(_jsonKey, source);
    if (!mounted) return;
    _jsonEditor.markSaved();
    _watEditor.markSaved();
    setState(() {
      _saved = true;
      _compileError = null;
    });
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _saved = false);
  }

  Future<void> _compileAndUpload() async {
    _watEditor.flush();
    final watSource = _watEditor.document.content.trim();
    if (watSource.isEmpty) {
      setState(() => _compileError = 'WAT kodu boş.');
      return;
    }

    setState(() {
      _compiling = true;
      _compileError = null;
    });

    try {
      final result = await ServiceScope.of(context).wasm.compileWat(
        name: 'script-${DateTime.now().millisecondsSinceEpoch}',
        watSource: watSource,
        entrypoint: 'run',
        timeoutMs: 30000,
      );

      // SharedPreferences'a da kaydet (editör içeriği)
      final p = await SharedPreferences.getInstance();
      await p.setString(_watKey, watSource);
      _watEditor.markSaved();

      // WasmModuleScreen listesine de ekle
      const modulesKey = 'aetheros_wasm_modules';
      final rawList = p.getStringList(modulesKey) ?? [];
      final alreadyExists = rawList.any((s) {
        try { return (jsonDecode(s) as Map)['hash'] == result.hash; }
        catch (_) { return false; }
      });
      if (!alreadyExists) {
        rawList.insert(0, jsonEncode({
          'hash':       result.hash,
          'size':       result.size,
          'filename':   'script-${DateTime.now().millisecondsSinceEpoch}.wasm',
          'uploadedAt': DateTime.now().millisecondsSinceEpoch,
        }));
        await p.setStringList(modulesKey, rawList);
      }

      if (!mounted) return;
      setState(() { _compiling = false; _saved = true; _compileError = null; });

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          context.l10n.compiledLoaded(result.hash.substring(0, 16), result.size),
        ),
        backgroundColor: AetherStatus.success,
        duration: const Duration(seconds: 3),
      ));

      await Future<void>.delayed(const Duration(seconds: 2));
      if (mounted) setState(() => _saved = false);

    } catch (e) {
      if (!mounted) return;
      setState(() {
        _compiling    = false;
        _compileError = userFacingError(e, context.l10n);
      });
    }
  }

  void _applyTemplate(_Template t) {
    final editor = _tabs.index == 0 ? _watEditor : _jsonEditor;
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AetherThemeTokens.of(context).panel,
        title: Text(context.l10n.templateTitle(t.name), style: const TextStyle(fontSize: 15)),
        content: Text(
          context.l10n.currentContentWillBeReplaced,
          style: TextStyle(color: AetherAdaptive.secondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.cancel,
                style: TextStyle(color: AetherAdaptive.tertiary)),
          ),
          TextButton(
            onPressed: () {
              editor.setContent(t.code);
              Navigator.pop(context);
              setState(() {});
            },
            child: Text(context.l10n.apply,
                style: TextStyle(color: AetherAccent.primary)),
          ),
        ],
      ),
    );
  }

  void _copy() {
    final editor = _tabs.index == 0 ? _watEditor : _jsonEditor;
    editor.flush();
    Clipboard.setData(ClipboardData(text: editor.document.content));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(context.l10n.codeCopied),
      backgroundColor: AetherAccent.primary,
      duration: Duration(seconds: 1),
    ));
  }

  void _clear() {
    final editor = _tabs.index == 0 ? _watEditor : _jsonEditor;
    editor.setContent('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isWat  = _tabs.index == 0;
    final templates = isWat ? _watTemplates : _jsonTemplates;

    return Scaffold(
      backgroundColor: AetherThemeTokens.of(context).canvas,
      appBar: widget.embedded ? null : AppBar(
        backgroundColor: AetherThemeTokens.of(context).canvas,
        title: Text(context.l10n.scriptEditor,
            style: TextStyle()),
        actions: [
          // WAT sekmesi → Derle & Yükle | JSON sekmesi → Kaydet
          if (_compiling)
            const Padding(
              padding: EdgeInsets.all(14),
              child: SizedBox(
                width: 18, height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AetherAccent.primary,
                ),
              ),
            )
          else ...[
            if (_tabs.index == 0)
              IconButton(
                icon: const Icon(Icons.save_outlined, color: AetherAdaptive.secondary),
                tooltip: context.l10n.saveWat,
                onPressed: () async {
                  _watEditor.flush();
                  final p = await SharedPreferences.getInstance();
                  await p.setString(_watKey, _watEditor.document.content);
                  _watEditor.markSaved();
                  if (mounted) setState(() => _saved = true);
                },
              ),
            IconButton(
              icon: Icon(
                _tabs.index == 0 ? Icons.play_arrow : Icons.save,
                color: _saved ? AetherStatus.success : AetherAccent.primary,
              ),
              tooltip: _tabs.index == 0 ? 'Derle & Yükle' : 'Workflow JSON kaydet',
              onPressed: _tabs.index == 0 ? _compileAndUpload : _saveJson,
            ),
          ],
          // Kopyala
          IconButton(
            icon: const Icon(Icons.copy, color: AetherAdaptive.secondary),
            tooltip: context.l10n.copy,
            onPressed: _copy,
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AetherAccent.primary,
          labelColor: AetherAccent.primary,
          unselectedLabelColor: AetherAdaptive.tertiary,
          tabs: const [
            Tab(text: 'WAT  (WebAssembly Text)'),
            Tab(text: 'Workflow JSON'),
          ],
        ),
      ),
      body: Column(children: [
        // ── Derleme hatası banner ─────────────────────
        if (_compileError != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            color: AetherStatus.dangerContainer,
            child: Row(children: [
              const Icon(Icons.error_outline,
                  color: AetherStatus.danger, size: 14),
              const SizedBox(width: 8),
              Expanded(child: Text(
                _compileError!,
                style: const TextStyle(
                    color: AetherStatus.danger, fontSize: 11),
              )),
              InkWell(
                onTap: () => setState(() => _compileError = null),
                child: const Icon(Icons.close,
                    color: AetherAdaptive.tertiary, size: 14),
              ),
            ]),
          ),
        // ── Şablon seçici ────────────────────────────
        _TemplateBar(
          templates: templates,
          onSelect: _applyTemplate,
          onClear: _clear,
        ),
        // ── Editör ───────────────────────────────────
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              AetherCodeEditor(
                key: const ValueKey('wat-editor'),
                controller: _watEditor,
                onDirtyChanged: () {
                  if (mounted) setState(() {});
                },
              ),
              AetherCodeEditor(
                key: const ValueKey('json-editor'),
                controller: _jsonEditor,
                onDirtyChanged: () {
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ),
        // ── Alt not ──────────────────────────────────
        _CompilerNotice(isWat: isWat),
      ]),
    );
  }
}

// ── Şablon seçici bar ─────────────────────────────────────

