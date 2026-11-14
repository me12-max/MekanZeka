import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../application/services/workspace_service.dart';
import '../../core/app_error.dart';
import '../../l10n/app_localizations.dart';
import '../design/aether_theme.dart';

/// Quick Open file picker (Ctrl/Cmd+P).
class QuickOpen extends StatefulWidget {
  const QuickOpen({
    super.key,
    required this.workspace,
    required this.onOpen,
    required this.onClose,
  });

  final WorkspaceService workspace;
  final ValueChanged<String> onOpen;
  final VoidCallback onClose;

  @override
  State<QuickOpen> createState() => _QuickOpenState();
}

class _QuickOpenState extends State<QuickOpen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  List<String> _results = [];
  int _selected = 0;
  bool _loading = false;
  String? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load('');
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load(String q) async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final files = await widget.workspace.listFiles(query: q);
      if (!mounted || gen != _gen) return;
      setState(() {
        _results = files;
        _selected = 0;
        _loading = false;
      });
    } catch (e, st) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _results = [];
        _loading = false;
        _error = reportError(e, st, where: 'Hızlı aç', l10n: context.l10n);
      });
    }
  }

  String _fileName(String path) {
    final parts = path.replaceAll('\\', '/').split('/');
    return parts.isEmpty ? path : parts.last;
  }

  void _openSelected() {
    if (_results.isEmpty) return;
    widget.onOpen(_results[_selected]);
    widget.onClose();
  }

  void _move(int delta) {
    if (_results.isEmpty) return;
    setState(() {
      _selected = (_selected + delta).clamp(0, _results.length - 1);
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _move(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter) {
      _openSelected();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Material(
      color: t.overlay,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onClose,
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Focus(
              onKeyEvent: _onKey,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560, maxHeight: 420),
                child: Container(
                  decoration: BoxDecoration(
                    color: t.popup,
                    borderRadius: AetherRadius.dialogR,
                    boxShadow: AetherShadows.commandPalette,
                    border: Border.all(color: t.border),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(AetherSpacing.sm),
                        child: TextField(
                          controller: _controller,
                          focusNode: _focus,
                          style: AetherTypography.uiBody.copyWith(
                            color: t.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: context.l10n.searchByFileName,
                            prefixIcon: Icon(AetherIcons.file,
                                size: 18, color: t.textTertiary),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                          onChanged: _load,
                          onSubmitted: (_) => _openSelected(),
                        ),
                      ),
                      if (_loading)
                        const LinearProgressIndicator(minHeight: 2)
                      else
                        Divider(height: 1, color: t.border),
                      Expanded(child: _body(t)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AetherThemeTokens t) {
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(AetherSpacing.md),
        child: Text(
          _error!,
          style: AetherTypography.uiCaption.copyWith(color: AetherStatus.danger),
        ),
      );
    }
    if (!_loading && _results.isEmpty) {
      return Center(
        child: Text(
          context.l10n.fileNotFound,
          style: AetherTypography.uiCaption.copyWith(
            color: t.textTertiary,
          ),
        ),
      );
    }
    return ListView.builder(
      itemCount: _results.length,
      itemBuilder: (context, i) {
        final path = _results[i];
        final sel = i == _selected;
        return InkWell(
          onTap: () {
            widget.onOpen(path);
            widget.onClose();
          },
          onHover: (_) => setState(() => _selected = i),
          child: Container(
            color: sel
                ? AetherInteraction.resolve(
                    AetherInteractionState.selected,
                    base: t.popup,
                  ).background
                : null,
            padding: const EdgeInsets.symmetric(
              horizontal: AetherSpacing.md,
              vertical: AetherSpacing.sm,
            ),
            child: Row(
              children: [
                Icon(AetherIcons.fileCode,
                    size: 14, color: t.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _fileName(path),
                    style: AetherTypography.fileName.copyWith(
                      color: t.textPrimary,
                    ),
                  ),
                ),
                Flexible(
                  child: Text(
                    path,
                    style: AetherTypography.filePath.copyWith(
                      color: t.textTertiary,
                    ),
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
