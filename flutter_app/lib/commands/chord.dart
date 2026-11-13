import 'package:flutter/foundation.dart';

/// Tuş kombinasyonundaki değiştiriciler.
enum ChordModifier { ctrl, alt, shift, meta }

const _namedKeys = <String>{
  'tab', 'escape', 'enter', 'space', 'left', 'right', 'up', 'down',
  'backspace', 'delete', 'home', 'end', 'pageup', 'pagedown', //
};
const _punctKeys = <String>{'\\', '/', '.', ',', ';', "'", '[', ']', '-', '=', '`'};
final _letterOrDigit = RegExp(r'^[a-z0-9]$');
final _fKey = RegExp(r'^f([1-9]|1[0-2])$');

/// macOS / iOS mu? Kısayol gösteriminde ⌘ biçimi için.
bool get isApplePlatform =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Tanınan (ve [Chord]'a konabilen) tuş adı mı? Küçük harfli kanonik ad.
bool isValidChordKey(String k) =>
    _letterOrDigit.hasMatch(k) ||
    _fKey.hasMatch(k) ||
    _namedKeys.contains(k) ||
    _punctKeys.contains(k);

/// Arayüzden bağımsız tuş kombinasyonu: "ctrl+shift+p", "f12", "alt+z".
///
/// Metin biçimi `+` ile ayrılır, son parça tuştur; değiştirici adları
/// ctrl/alt/shift/meta (takma adlar: control, option, cmd, command, super, win).
@immutable
class Chord {
  const Chord(this.mods, this.key);

  final Set<ChordModifier> mods;

  /// Küçük harfli kanonik tuş adı (`p`, `f12`, `tab`, `\`, …).
  final String key;

  static const _alias = <String, ChordModifier>{
    'ctrl': ChordModifier.ctrl,
    'control': ChordModifier.ctrl,
    'alt': ChordModifier.alt,
    'option': ChordModifier.alt,
    'shift': ChordModifier.shift,
    'meta': ChordModifier.meta,
    'cmd': ChordModifier.meta,
    'command': ChordModifier.meta,
    'super': ChordModifier.meta,
    'win': ChordModifier.meta,
  };

  /// Geçersizse (bilinmeyen değiştirici/tuş, yinelenen değiştirici, boş parça) `null`.
  static Chord? tryParse(String input) {
    final s = input.trim().toLowerCase();
    if (s.isEmpty) return null;
    final parts = s.split('+');
    if (parts.any((p) => p.isEmpty)) return null;
    final key = parts.last;
    if (!isValidChordKey(key)) return null;
    final mods = <ChordModifier>{};
    for (final p in parts.take(parts.length - 1)) {
      final m = _alias[p];
      if (m == null || !mods.add(m)) return null;
    }
    return Chord(mods, key);
  }

  /// Genel (global) kısayol olarak güvenli mi? Değiştiricisiz harf/rakam/noktalama
  /// yazmayı bozardı; yalnızca Ctrl/Alt/Meta'lı kombinasyonlar ile F tuşları
  /// kabul edilir. Çıplak Esc kaplamaları kapatmaya ayrılmıştır (atanamaz).
  bool get isGlobalSafe =>
      mods.contains(ChordModifier.ctrl) ||
      mods.contains(ChordModifier.alt) ||
      mods.contains(ChordModifier.meta) ||
      _fKey.hasMatch(key);

  /// Kanonik metin: sıra ctrl, alt, shift, meta; sonra tuş.
  String get normalized => [
        for (final m in ChordModifier.values)
          if (mods.contains(m)) m.name,
        key,
      ].join('+');

  /// macOS karşılığı: `ctrl` → `meta` (zaten `meta` varsa dokunulmaz).
  Chord toMac() {
    if (!mods.contains(ChordModifier.ctrl) || mods.contains(ChordModifier.meta)) {
      return this;
    }
    return Chord(
      {...mods}..remove(ChordModifier.ctrl)..add(ChordModifier.meta),
      key,
    );
  }

  static const _keyLabel = <String, String>{
    'escape': 'Esc',
    'pageup': 'PgUp',
    'pagedown': 'PgDn',
    'left': '←',
    'right': '→',
    'up': '↑',
    'down': '↓',
    'tab': 'Tab',
    'enter': 'Enter',
    'space': 'Space',
    'backspace': 'Backspace',
    'delete': 'Delete',
    'home': 'Home',
    'end': 'End',
  };

  String get _keyDisplay => _keyLabel[key] ?? key.toUpperCase();

  /// Kullanıcıya gösterim: "Ctrl+Shift+P" ya da (macOS) "⌃⇧P".
  String display({required bool isMac}) {
    if (isMac) {
      const sym = {
        ChordModifier.ctrl: '⌃',
        ChordModifier.alt: '⌥',
        ChordModifier.shift: '⇧',
        ChordModifier.meta: '⌘',
      };
      return [
        for (final m in ChordModifier.values)
          if (mods.contains(m)) sym[m]!,
        _keyDisplay,
      ].join();
    }
    const name = {
      ChordModifier.ctrl: 'Ctrl',
      ChordModifier.alt: 'Alt',
      ChordModifier.shift: 'Shift',
      ChordModifier.meta: 'Meta',
    };
    return [
      for (final m in ChordModifier.values)
        if (mods.contains(m)) name[m]!,
      _keyDisplay,
    ].join('+');
  }

  @override
  bool operator ==(Object other) =>
      other is Chord && other.normalized == normalized;

  @override
  int get hashCode => normalized.hashCode;

  @override
  String toString() => normalized;
}
