import 'package:flutter/material.dart';
import 'package:re_editor/re_editor.dart' show CodeEditorTapRegion;

import '../../commands/mobile_chords.dart';
import '../../editor/editor_actions.dart';
import '../design/aether_theme.dart';

/// Yazılım klavyesinin üstündeki aksesuar çubuğu (mobil editör).
///
/// Sol: Tab / Shift+Tab ve yapışkan Ctrl · Alt · Fn. Orta (kaydırılır): oklar,
/// Home/End, geri al/yinele ve kod sembolleri; Ctrl/Alt/Fn "kurulu" iken bunun
/// yerine o değiştiriciyle çalışan eylemler ([MobileChords]) gösterilir. Sağ:
/// klavyeyi gizle.
///
/// Çubuk hiçbir şeyi kendisi çalıştırmaz; callback'lerle bildirir. Düğmeler
/// odak almaz (aksi halde editör odağı kaybeder ve klavye kapanır).
class AetherEditorAccessoryBar extends StatefulWidget {
  const AetherEditorAccessoryBar({
    super.key,
    required this.onInsert,
    required this.onAction,
    required this.onChord,
    this.height = 44,
  });

  final ValueChanged<String> onInsert;
  final ValueChanged<EditorAction> onAction;
  final ValueChanged<MobileChord> onChord;
  final double height;

  /// Sık kullanılan kod sembolleri.
  static const symbols = <String>[
    '{', '}', '(', ')', '[', ']', '<', '>', ';', ':', '"', "'", '/', '\\',
    '|', '=', '+', '-', '*', '&', '!', '?', '_', '#', '@', r'$', '%', '^',
    '~', '`',
  ];

  @override
  State<AetherEditorAccessoryBar> createState() =>
      _AetherEditorAccessoryBarState();
}

class _AetherEditorAccessoryBarState extends State<AetherEditorAccessoryBar> {
  MobileModifier? _armed;

  void _toggle(MobileModifier m) =>
      setState(() => _armed = _armed == m ? null : m);

  void _runChord(MobileChord c) {
    setState(() => _armed = null); // tek seferlik
    widget.onChord(c);
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final armed = _armed;

    Widget divider() => Container(
          width: 1,
          margin: const EdgeInsets.symmetric(vertical: 8),
          color: t.border,
        );

    final middle = <Widget>[
      if (armed == null) ...[
        _Key.icon(Icons.arrow_back, 'Left',
            () => widget.onAction(EditorAction.moveLeft)),
        _Key.icon(Icons.arrow_forward, 'Right',
            () => widget.onAction(EditorAction.moveRight)),
        _Key.icon(Icons.arrow_upward, 'Up',
            () => widget.onAction(EditorAction.moveUp)),
        _Key.icon(Icons.arrow_downward, 'Down',
            () => widget.onAction(EditorAction.moveDown)),
        _Key.text('Home', 'Line start',
            () => widget.onAction(EditorAction.lineStart)),
        _Key.text(
            'End', 'Line end', () => widget.onAction(EditorAction.lineEnd)),
        _Key.icon(Icons.undo, 'Undo', () => widget.onAction(EditorAction.undo)),
        _Key.icon(Icons.redo, 'Redo', () => widget.onAction(EditorAction.redo)),
        for (final s in AetherEditorAccessoryBar.symbols)
          _Key.text(s, 'Insert $s', () => widget.onInsert(s), mono: true),
      ] else
        for (final c in MobileChords.of(armed))
          _ChordKey(chord: c, onTap: () => _runChord(c)),
    ];

    // re_editor, editör dışındaki her dokunuşta odağı bırakır (klavye kapanır,
    // çubuk kaybolur). CodeEditorTapRegion çubuğu "editörün parçası" sayar.
    return CodeEditorTapRegion(
      child: ExcludeFocus(
      child: Material(
        color: t.chrome,
        child: Container(
          height: widget.height,
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: t.border, width: 1)),
          ),
          child: Row(
            children: [
              _Key.text('Tab', 'Indent',
                  () => widget.onAction(EditorAction.indent)),
              _Key.text('⇤', 'Outdent',
                  () => widget.onAction(EditorAction.outdent)),
              _Key.text('Ctrl', 'Control shortcuts',
                  () => _toggle(MobileModifier.ctrl),
                  selected: armed == MobileModifier.ctrl),
              _Key.text('Alt', 'Alt shortcuts', () => _toggle(MobileModifier.alt),
                  selected: armed == MobileModifier.alt),
              _Key.text('Fn', 'Function keys', () => _toggle(MobileModifier.fn),
                  selected: armed == MobileModifier.fn),
              divider(),
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: middle,
                ),
              ),
              divider(),
              _Key.icon(Icons.keyboard_hide_outlined, 'Hide keyboard',
                  () => widget.onAction(EditorAction.hideKeyboard)),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

/// Tek bir aksesuar düğmesi. Odak almaz; 44 dp yüksekliğe uyar.
class _Key extends StatelessWidget {
  const _Key._({
    required this.semanticsLabel,
    required this.onTap,
    this.label,
    this.icon,
    this.selected = false,
    this.mono = false,
  });

  factory _Key.text(String label, String semantics, VoidCallback onTap,
          {bool selected = false, bool mono = false}) =>
      _Key._(
        label: label,
        semanticsLabel: semantics,
        onTap: onTap,
        selected: selected,
        mono: mono,
      );

  factory _Key.icon(IconData icon, String semantics, VoidCallback onTap) =>
      _Key._(icon: icon, semanticsLabel: semantics, onTap: onTap);

  final String? label;
  final IconData? icon;
  final String semanticsLabel;
  final VoidCallback onTap;
  final bool selected;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final fg = selected ? t.onAccent : t.textPrimary;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticsLabel,
      excludeSemantics: true,
      child: InkWell(
        canRequestFocus: false,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 40),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          margin: const EdgeInsets.symmetric(horizontal: 1, vertical: 4),
          decoration: BoxDecoration(
            color: selected ? t.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: icon != null
              ? Icon(icon, size: 18, color: fg)
              : Text(
                  label!,
                  style: (mono ? AetherTypography.code : AetherTypography.uiBody)
                      .copyWith(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: fg,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Kurulu değiştiriciyle çalışan eylem: "S  Kaydet".
class _ChordKey extends StatelessWidget {
  const _ChordKey({required this.chord, required this.onTap});

  final MobileChord chord;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Semantics(
      button: true,
      label: '${chord.key} ${chord.label}',
      excludeSemantics: true,
      child: InkWell(
        canRequestFocus: false,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          decoration: BoxDecoration(
            color: t.elevated,
            border: Border.all(color: t.border),
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                chord.key,
                style: AetherTypography.code.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: t.accent,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                chord.label,
                style: AetherTypography.uiMicro.copyWith(color: t.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
