import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../commands/chord.dart' show isApplePlatform;
import '../../commands/command.dart';
import '../../commands/command_context.dart';
import '../../commands/command_executor.dart';
import '../../commands/command_registry.dart';
import '../../commands/command_search.dart';
import '../../commands/keymap_controller.dart';
import '../../l10n/app_localizations.dart';
import '../design/aether_theme.dart';
import '../localized_labels.dart';

/// Modal command palette (Ctrl/Cmd+Shift+P).
class CommandPalette extends StatefulWidget {
  const CommandPalette({
    super.key,
    required this.registry,
    required this.executor,
    required this.context,
    required this.keys,
    required this.onClose,
    this.onExecute,
  });

  final CommandRegistry registry;
  final CommandExecutor executor;
  final CommandContext context;

  /// Kısayol gösterimi ve "son kullanılanlar" kaynağı.
  final KeymapController keys;
  final VoidCallback onClose;

  /// When set, shell owns execution (overlays, save conflict UI, error SnackBars).
  final Future<void> Function(String commandId)? onExecute;

  @override
  State<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<CommandPalette> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  List<Command> _results = [];
  int _selected = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Yerel değişince başlıklar da yeniden çözülür (initState'te context yok).
    _results = _rank(_controller.text);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  List<Command> _rank(String q) => rankCommands(
        localizeCommands(widget.registry.all, context.l10n),
        q,
        recents: widget.keys.recents,
      );

  bool get _isMac => isApplePlatform;

  bool _enabled(Command c) => c.isEnabled(widget.context);

  void _query(String q) {
    setState(() {
      _results = _rank(q);
      _selected = 0;
    });
  }

  Future<void> _run(Command cmd) async {
    if (!_enabled(cmd)) return; // devre dışı komut çalışmaz, palet açık kalır
    widget.onClose();
    if (widget.onExecute != null) {
      await widget.onExecute!(cmd.id);
    } else {
      await widget.executor.execute(cmd.id, widget.context);
    }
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
      if (_results.isNotEmpty) {
        _run(_results[_selected]);
      }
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
            onTap: () {}, // absorb so backdrop close does not fire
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
                            hintText: context.l10n.commandPaletteHint,
                            prefixIcon: Icon(AetherIcons.search,
                                size: 18, color: t.textTertiary),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                          onChanged: _query,
                          onSubmitted: (_) {
                            if (_results.isNotEmpty) _run(_results[_selected]);
                          },
                        ),
                      ),
                      Divider(height: 1, color: t.border),
                      Expanded(
                        child: _results.isEmpty
                            ? Center(
                                child: Text(
                                  context.l10n.noMatchingCommand,
                                  style: AetherTypography.uiCaption.copyWith(
                                    color: t.textTertiary,
                                  ),
                                ),
                              )
                            : ListView.builder(
                                itemCount: _results.length,
                                itemBuilder: (context, i) {
                                  final cmd = _results[i];
                                  final sel = i == _selected;
                                  final on = _enabled(cmd);
                                  final chord = widget.keys.keymap
                                      .displayFor(cmd.id, isMac: _isMac);
                                  final recent = _controller.text.isEmpty &&
                                      widget.keys.recents.contains(cmd.id);
                                  return InkWell(
                                    onTap: on ? () => _run(cmd) : null,
                                    onHover: (_) =>
                                        setState(() => _selected = i),
                                    child: Container(
                                      constraints: const BoxConstraints(
                                          minHeight: 48),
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
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  cmd.title,
                                                  style: AetherTypography
                                                      .uiBody
                                                      .copyWith(
                                                    color: on
                                                        ? t.textPrimary
                                                        : t.textTertiary,
                                                  ),
                                                ),
                                                Text(
                                                  recent
                                                      ? context.l10n.recentCommandSubtitle(cmd.category)
                                                      : cmd.category,
                                                  style: AetherTypography
                                                      .uiMicro
                                                      .copyWith(
                                                    color: t.textTertiary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (chord != null)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                border: Border.all(
                                                    color: t.border),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                chord,
                                                style: AetherTypography
                                                    .uiMicro
                                                    .copyWith(
                                                  color: t.textSecondary,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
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
}
