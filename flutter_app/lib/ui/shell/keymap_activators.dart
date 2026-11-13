import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../commands/chord.dart';

const _fKeys = <LogicalKeyboardKey>[
  LogicalKeyboardKey.f1, LogicalKeyboardKey.f2, LogicalKeyboardKey.f3,
  LogicalKeyboardKey.f4, LogicalKeyboardKey.f5, LogicalKeyboardKey.f6,
  LogicalKeyboardKey.f7, LogicalKeyboardKey.f8, LogicalKeyboardKey.f9,
  LogicalKeyboardKey.f10, LogicalKeyboardKey.f11, LogicalKeyboardKey.f12, //
];

const _named = <String, LogicalKeyboardKey>{
  'tab': LogicalKeyboardKey.tab,
  'escape': LogicalKeyboardKey.escape,
  'enter': LogicalKeyboardKey.enter,
  'space': LogicalKeyboardKey.space,
  'left': LogicalKeyboardKey.arrowLeft,
  'right': LogicalKeyboardKey.arrowRight,
  'up': LogicalKeyboardKey.arrowUp,
  'down': LogicalKeyboardKey.arrowDown,
  'backspace': LogicalKeyboardKey.backspace,
  'delete': LogicalKeyboardKey.delete,
  'home': LogicalKeyboardKey.home,
  'end': LogicalKeyboardKey.end,
  'pageup': LogicalKeyboardKey.pageUp,
  'pagedown': LogicalKeyboardKey.pageDown,
  '\\': LogicalKeyboardKey.backslash,
  '/': LogicalKeyboardKey.slash,
  '.': LogicalKeyboardKey.period,
  ',': LogicalKeyboardKey.comma,
  ';': LogicalKeyboardKey.semicolon,
  "'": LogicalKeyboardKey.quote,
  '[': LogicalKeyboardKey.bracketLeft,
  ']': LogicalKeyboardKey.bracketRight,
  '-': LogicalKeyboardKey.minus,
  '=': LogicalKeyboardKey.equal,
  '`': LogicalKeyboardKey.backquote,
};

/// [Chord] tuş adının Flutter karşılığı; tanınmıyorsa `null`.
LogicalKeyboardKey? logicalKeyFor(String key) {
  final named = _named[key];
  if (named != null) return named;
  if (key.length == 1) {
    final u = key.codeUnitAt(0);
    // Harf/rakam için mantıksal tuş kimliği ASCII koduna eşittir.
    if ((u >= 0x61 && u <= 0x7a) || (u >= 0x30 && u <= 0x39)) {
      return LogicalKeyboardKey(u);
    }
  }
  final m = RegExp(r'^f(\d{1,2})$').firstMatch(key);
  if (m != null) {
    final n = int.parse(m.group(1)!);
    if (n >= 1 && n <= 12) return _fKeys[n - 1];
  }
  return null;
}

/// [Chord] → [SingleActivator]; tuş tanınmıyorsa `null`.
SingleActivator? activatorFor(Chord c) {
  final k = logicalKeyFor(c.key);
  if (k == null) return null;
  return SingleActivator(
    k,
    control: c.mods.contains(ChordModifier.ctrl),
    alt: c.mods.contains(ChordModifier.alt),
    shift: c.mods.contains(ChordModifier.shift),
    meta: c.mods.contains(ChordModifier.meta),
  );
}

/// Basılan tuş olayı → [Chord] (tuş atama ekranında kayıt için). Yalnızca
/// değiştirici tuşa basıldıysa ya da tuş tanınmıyorsa `null`.
Chord? chordFromEvent(KeyEvent e, {required Set<LogicalKeyboardKey> pressed}) {
  final id = e.logicalKey;
  String? key;
  for (final entry in _named.entries) {
    if (entry.value == id) key = entry.key;
  }
  for (var i = 0; i < _fKeys.length; i++) {
    if (_fKeys[i] == id) key = 'f${i + 1}';
  }
  final label = id.keyLabel.toLowerCase();
  if (key == null && label.length == 1 && isValidChordKey(label)) key = label;
  if (key == null) return null;
  bool has(LogicalKeyboardKey a, LogicalKeyboardKey b) =>
      pressed.contains(a) || pressed.contains(b);
  return Chord({
    if (has(LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.controlRight))
      ChordModifier.ctrl,
    if (has(LogicalKeyboardKey.altLeft, LogicalKeyboardKey.altRight))
      ChordModifier.alt,
    if (has(LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.shiftRight))
      ChordModifier.shift,
    if (has(LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.metaRight))
      ChordModifier.meta,
  }, key);
}
