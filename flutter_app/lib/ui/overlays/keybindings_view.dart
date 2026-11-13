import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../commands/chord.dart';
import '../../commands/command.dart';
import '../../commands/command_registry.dart';
import '../../commands/keymap_controller.dart';
import '../../l10n/app_localizations.dart';
import '../design/aether_theme.dart';
import '../localized_labels.dart';
import '../shell/keymap_activators.dart';

/// Klavye kısayolları ekranını açar (komut: `workbench.keyboardShortcuts`).
Future<void> showKeybindings(
  BuildContext context, {
  required CommandRegistry registry,
  required KeymapController keys,
}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => KeybindingsView(registry: registry, keys: keys),
    ));

/// Tüm komutlar + etkin kısayolları; dokununca düzenleme penceresi.
class KeybindingsView extends StatefulWidget {
  const KeybindingsView({super.key, required this.registry, required this.keys});

  final CommandRegistry registry;
  final KeymapController keys;

  @override
  State<KeybindingsView> createState() => _KeybindingsViewState();
}

class _KeybindingsViewState extends State<KeybindingsView> {
  String _query = '';

  List<Command> get _commands {
    final q = _query.trim().toLowerCase();
    final all = [...localizeCommands(widget.registry.all, context.l10n)]..sort((a, b) {
        final c = a.category.compareTo(b.category);
        return c != 0 ? c : a.title.compareTo(b.title);
      });
    if (q.isEmpty) return all;
    return [
      for (final c in all)
        if (c.title.toLowerCase().contains(q) ||
            c.id.toLowerCase().contains(q) ||
            c.category.toLowerCase().contains(q) ||
            (widget.keys.keymap.displayFor(c.id, isMac: isApplePlatform) ?? '')
                .toLowerCase()
                .contains(q))
          c,
    ];
  }

  Future<void> _resetAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.resetAllShortcutsTitle),
        content: Text(context.l10n.resetAllShortcutsBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.l10n.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.l10n.reset)),
        ],
      ),
    );
    if (ok == true) widget.keys.resetAll();
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.keyboardShortcuts),
        actions: [
          ListenableBuilder(
            listenable: widget.keys,
            builder: (_, __) => TextButton(
              onPressed:
                  widget.keys.overrides.isEmpty ? null : _resetAll,
              child: Text(context.l10n.resetAll),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AetherSpacing.sm),
            child: TextField(
              decoration: InputDecoration(
                hintText: context.l10n.searchCommandOrShortcut,
                prefixIcon:
                    Icon(AetherIcons.search, size: 18, color: t.textTertiary),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.keys,
              builder: (context, _) {
                final km = widget.keys.keymap;
                final list = _commands;
                if (list.isEmpty) {
                  return Center(
                    child: Text(context.l10n.noMatchingCommand,
                        style: AetherTypography.uiCaption
                            .copyWith(color: t.textTertiary)),
                  );
                }
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final c = list[i];
                    final chords = km.chordsFor(c.id);
                    final conflict = chords.any(km.conflicts.containsKey);
                    return ListTile(
                      minVerticalPadding: 8,
                      title: Text(c.title,
                          style: AetherTypography.uiBody
                              .copyWith(color: t.textPrimary)),
                      subtitle: Text(
                        widget.keys.isCustomized(c.id)
                            ? context.l10n.customizedCommandSubtitle(c.category)
                            : c.category,
                        style: AetherTypography.uiMicro
                            .copyWith(color: t.textTertiary),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (conflict)
                            Tooltip(
                              message: context.l10n.shortcutConflict,
                              child: Icon(Icons.warning_amber_rounded,
                                  size: 18, color: AetherStatus.warning),
                            ),
                          const SizedBox(width: 6),
                          _ChordBadge(
                            text: chords.isEmpty
                                ? 'Atanmamış'
                                : Chord.tryParse(chords.first)
                                        ?.display(isMac: isApplePlatform) ??
                                    chords.first,
                            dim: chords.isEmpty,
                          ),
                        ],
                      ),
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) =>
                            _EditShortcutDialog(
                                command: c,
                                keys: widget.keys,
                                registry: widget.registry),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ChordBadge extends StatelessWidget {
  const _ChordBadge({required this.text, this.dim = false});
  final String text;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: AetherTypography.uiMicro
            .copyWith(color: dim ? t.textTertiary : t.textSecondary),
      ),
    );
  }
}

/// Kısayol düzenleme: tuşa basarak YA DA metin olarak ("ctrl+alt+k") atama.
/// Metin alanı dokunmatik cihazlar (donanım klavyesi yok) için şarttır.
class _EditShortcutDialog extends StatefulWidget {
  const _EditShortcutDialog({
    required this.command,
    required this.keys,
    required this.registry,
  });
  final Command command;
  final CommandRegistry registry;
  final KeymapController keys;

  @override
  State<_EditShortcutDialog> createState() => _EditShortcutDialogState();
}

class _EditShortcutDialogState extends State<_EditShortcutDialog> {
  final _text = TextEditingController();
  final _capture = FocusNode(debugLabel: 'ShortcutCapture');
  Chord? _chord;

  @override
  void initState() {
    super.initState();
    final cur = widget.keys.keymap.chordsFor(widget.command.id);
    if (cur.isNotEmpty) {
      _text.text = cur.first;
      _chord = Chord.tryParse(cur.first);
    }
    _capture.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _capture.dispose();
    super.dispose();
  }

  void _set(Chord? c, {bool updateText = false}) {
    setState(() {
      _chord = c;
      if (updateText && c != null) _text.text = c.normalized;
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.handled;
    if (e.logicalKey == LogicalKeyboardKey.escape &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isMetaPressed) {
      node.unfocus(); // Esc: yakalamadan çık
      return KeyEventResult.handled;
    }
    final c = chordFromEvent(e, pressed: HardwareKeyboard.instance.logicalKeysPressed);
    if (c != null) _set(c, updateText: true);
    return KeyEventResult.handled;
  }

  String? get _problem {
    if (_text.text.trim().isEmpty) return null;
    final c = _chord;
    if (c == null) return 'Geçersiz kombinasyon (örnek: ctrl+alt+k, shift+f8)';
    if (!c.isGlobalSafe) {
      return 'Ctrl, Alt ya da Meta ile birlikte kullan (veya F tuşu)';
    }
    return null;
  }

  String? get _conflictTitle {
    final c = _chord;
    if (c == null || !c.isGlobalSafe) return null;
    return widget.keys
        .conflictFor(c.normalized, exceptCommandId: widget.command.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final cmd = widget.command;
    final c = _chord;
    final valid = c != null && c.isGlobalSafe;
    final conflict = _conflictTitle;
    return AlertDialog(
      title: Text(cmd.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Focus(
              focusNode: _capture,
              onKeyEvent: _onKey,
              child: GestureDetector(
                onTap: _capture.requestFocus,
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 56),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: _capture.hasFocus ? t.accent : t.border,
                      width: _capture.hasFocus ? 2 : 1,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    valid
                        ? c.display(isMac: isApplePlatform)
                        : (_capture.hasFocus
                            ? 'Kısayola şimdi bas…'
                            : 'Tuşa basarak atamak için dokun'),
                    style: AetherTypography.uiBody.copyWith(
                      color: valid ? t.textPrimary : t.textTertiary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AetherSpacing.sm),
            TextField(
              controller: _text,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: context.l10n.shortcutTypeHint,
                isDense: true,
              ),
              onChanged: (v) => _set(Chord.tryParse(v)),
            ),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_problem!,
                    style:
                        AetherTypography.uiCaption.copyWith(color: AetherStatus.danger)),
              ),
            if (conflict != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  context.l10n.shortcutTakenBy(_titleOf(conflict)),
                  style: AetherTypography.uiCaption.copyWith(color: AetherStatus.warning),
                ),
              ),
          ],
        ),
      ),
      actionsOverflowButtonSpacing: 4,
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.cancel)),
        if (widget.keys.isCustomized(cmd.id))
          TextButton(
            onPressed: () {
              widget.keys.reset(cmd.id);
              Navigator.pop(context);
            },
            child: Text(context.l10n.defaultLabel),
          ),
        if (widget.keys.keymap.chordsFor(cmd.id).isNotEmpty)
          TextButton(
            onPressed: () {
              widget.keys.unassign(cmd.id);
              Navigator.pop(context);
            },
            child: Text(context.l10n.remove),
          ),
        FilledButton(
          onPressed: valid
              ? () {
                  widget.keys.assign(cmd.id, c.normalized);
                  Navigator.pop(context);
                }
              : null,
          child: Text(context.l10n.save),
        ),
      ],
    );
  }

  String _titleOf(String id) {
    final c = widget.registry.lookup(id);
    return c == null ? id : localizeCommand(c, context.l10n).title;
  }
}
