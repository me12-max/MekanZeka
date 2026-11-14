import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import 'package:flutter/services.dart';

import '../../../application/service_scope.dart';
import '../../../core/app_error.dart';
import '../../../editor/editor_controller.dart';
import '../../../editor/editor_document.dart';
import '../../../src/rust/api/aetheros.dart' as rust;
import '../../../ui/design/aether_theme.dart';
import '../../../ui/widgets/aether_code_editor.dart';
import '../../../ui/widgets/aether_state_views.dart';
import '../domain/files_format.dart';

/// Standalone full-screen file editor.
///
/// Uses the same [AetherCodeEditor] surface as the workbench — no parallel
/// TextField path for source content.
class FileEditorScreen extends StatefulWidget {
  final String path;
  const FileEditorScreen({super.key, required this.path});

  @override
  State<FileEditorScreen> createState() => _FileEditorScreenState();
}

class _FileEditorScreenState extends State<FileEditorScreen> {
  EditorController? _editor;
  rust.WsFile? _file;
  String? _loadError;
  bool _saving = false;

  bool get _dirty => _editor?.isDirty ?? false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _editor?.flush();
    super.dispose();
  }

  String? _languageIdFor(String path) {
    final name = path.toLowerCase();
    final ext = name.contains('.') ? name.split('.').last : '';
    switch (ext) {
      case 'dart':
        return 'dart';
      case 'js':
      case 'mjs':
      case 'cjs':
        return 'javascript';
      case 'ts':
      case 'tsx':
        return 'typescript';
      case 'json':
        return 'json';
      case 'py':
        return 'python';
      case 'rs':
        return 'rust';
      case 'yaml':
      case 'yml':
        return 'yaml';
      case 'md':
      case 'markdown':
        return 'markdown';
      case 'xml':
      case 'html':
      case 'htm':
      case 'svg':
        return 'xml';
      case 'css':
      case 'scss':
        return 'css';
      case 'sh':
      case 'bash':
      case 'zsh':
        return 'bash';
      case 'sql':
        return 'sql';
      case 'go':
        return 'go';
      case 'wat':
      case 'wasm':
        return 'wat';
      default:
        return null;
    }
  }

  Future<void> _load() async {
    try {
      final f =
          await ServiceScope.read(context).workspace.readTextFile(widget.path);
      if (!mounted) return;
      final doc = EditorDocument(
        path: widget.path,
        content: f.content,
        version: f.version,
        workspaceVersion: f.version,
        languageId: _languageIdFor(widget.path),
        isReadonly: f.readonly,
      );
      setState(() {
        _file = f;
        _editor = EditorController(doc);
        _loadError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = userFacingError(e, context.l10n));
    }
  }

  Future<void> _save({bool overwrite = false}) async {
    final f = _file;
    final editor = _editor;
    if (f == null || editor == null || _saving) return;

    editor.flush();
    setState(() => _saving = true);
    final snapshot = editor.document.content;
    try {
      final w = await ServiceScope.of(context).workspace.writeTextFile(
        widget.path,
        snapshot,
        expectedVersion: overwrite ? null : f.version,
      );
      if (!mounted) return;
      editor.markSaved(workspaceVersion: w.version, savedContent: snapshot);
      setState(() => _file = w);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.savedDot)));
    } catch (e) {
      if (!mounted) return;
      if (isWriteConflict(e)) {
        await _resolveConflict();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(userFacingError(e, context.l10n)),
          backgroundColor: AetherStatus.danger,
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resolveConflict() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AetherThemeTokens.of(context).panel,
        title: Text(context.l10n.fileChangedTitle),
        content: Text(
          context.l10n.fileChangedBody,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancel'),
              child: Text(context.l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'reload'),
            child: Text(context.l10n.reloadDiscardMine),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'overwrite'),
            child: Text(context.l10n.overwrite),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'reload') await _load();
    if (choice == 'overwrite') await _save(overwrite: true);
  }

  Future<void> _export() async {
    final editor = _editor;
    if (editor == null) return;
    editor.flush();
    try {
      final bytes = Uint8List.fromList(utf8.encode(editor.document.content));
      final out = await FilePicker.platform.saveFile(
        dialogTitle: 'Dosyayı kaydet',
        fileName: baseName(widget.path),
        bytes: bytes,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            out == null ? 'Dışa aktarma iptal edildi.' : 'Dışa aktarıldı.'),
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(userFacingError(e, context.l10n)),
          backgroundColor: AetherStatus.danger,
        ));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    final editor = _editor;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: AetherThemeTokens.of(context).panel,
            title: Text(context.l10n.unsavedChangeExists),
            content: Text(context.l10n.leavingLosesChanges),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(context.l10n.stay)),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(context.l10n.leave)),
            ],
          ),
        );
        if (discard == true && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        backgroundColor: AetherThemeTokens.of(context).canvas,
        appBar: AppBar(
          title: Text(baseName(widget.path), overflow: TextOverflow.ellipsis),
          actions: [
            if (f != null && editor != null) ...[
              IconButton(
                icon: const Icon(Icons.copy),
                tooltip: context.l10n.copy,
                onPressed: () async {
                  editor.flush();
                  await Clipboard.setData(
                      ClipboardData(text: editor.document.content));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(context.l10n.copiedToClipboard)));
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.file_upload_outlined),
                tooltip: context.l10n.exportAction,
                onPressed: _export,
              ),
              if (!f.readonly)
                IconButton(
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(Icons.save,
                          color: _dirty ? AetherAccent.primary : null),
                  tooltip: context.l10n.save,
                  onPressed: _dirty && !_saving ? () => _save() : null,
                ),
            ],
          ],
        ),
        body: _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(AetherSpacing.xl),
                  child: Text(
                    _loadError!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AetherAdaptive.secondary),
                  ),
                ),
              )
            : editor == null
                ? const AetherLoadingView()
                : Column(
                    children: [
                      if (f?.readonly == true)
                        MaterialBanner(
                          content: Text(context.l10n.fileReadOnly),
                          actions: [SizedBox.shrink()],
                        ),
                      Expanded(
                        child: AetherCodeEditor(
                          controller: editor,
                          onSave: (_) => _save(),
                          onDirtyChanged: () {
                            if (mounted) setState(() {});
                          },
                          readOnly: f?.readonly,
                        ),
                      ),
                      _StatusBar(
                        path: widget.path,
                        content: editor.document.content,
                        dirty: _dirty,
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({
    required this.path,
    required this.content,
    required this.dirty,
  });

  final String path;
  final String content;
  final bool dirty;

  @override
  Widget build(BuildContext context) {
    final size = formatSize(utf8.encode(content).length);
    return Container(
      width: double.infinity,
      color: AetherThemeTokens.of(context).panel,
      padding: const EdgeInsets.symmetric(
        horizontal: AetherSpacing.lg,
        vertical: 6,
      ),
      child: Text(
        '$path · $size${dirty ? ' · kaydedilmedi' : ''}',
        style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 11),
      ),
    );
  }
}
