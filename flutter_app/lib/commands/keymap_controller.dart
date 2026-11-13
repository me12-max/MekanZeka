import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_log.dart';
import 'chord.dart';
import 'keymap.dart';

/// Kullanıcı tuş özelleştirmeleri + son kullanılan komutlar; kalıcıdır.
///
/// [keymap] her değişiklikte yeniden çözülür; dinleyiciler (kabuk) bağlamaları
/// yeniden kurar. Depolama hataları sessizce yutulur (bellekte çalışmaya devam).
class KeymapController extends ChangeNotifier {
  KeymapController({this.maxRecents = 8});

  static const overridesKey = 'aether.keymap.overrides';
  static const recentsKey = 'aether.palette.recents';

  final int maxRecents;
  Map<String, List<String>> _overrides = {};
  List<String> _recents = [];
  Keymap _keymap = Keymap.build();

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Keymap get keymap => _keymap;
  List<String> get recents => List.unmodifiable(_recents);
  Map<String, List<String>> get overrides => Map.unmodifiable(_overrides);

  /// Komutun varsayılandan farklı atanıp atanmadığı.
  bool isCustomized(String commandId) => _overrides.containsKey(commandId);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      _overrides = decodeKeyOverrides(p.getString(overridesKey));
      _recents = p.getStringList(recentsKey) ?? [];
      _rebuild();
    } catch (e, st) {
      AppLog.warn('Tuş atamaları yüklenemedi; varsayılanlar kullanılıyor', e, st);
    }
  }

  /// Komutun atamalarını değiştirir. Geçersiz/güvensiz kombinasyon verilirse
  /// `false` döner ve hiçbir şey değişmez. Boş liste = atamasız.
  bool setChords(String commandId, List<String> chords) {
    final parsed = <String>[];
    for (final c in chords) {
      final p = Chord.tryParse(c);
      if (p == null || !p.isGlobalSafe) return false;
      parsed.add(p.normalized);
    }
    _overrides = {..._overrides, commandId: parsed};
    _rebuild();
    _persistOverrides();
    return true;
  }

  /// [chord] başka bir komuta atanmışsa onun kimliği (kendisi hariç).
  String? conflictFor(String chord, {required String exceptCommandId}) {
    final c = Chord.tryParse(chord);
    if (c == null) return null;
    for (final b in _keymap.bindings) {
      if (b.commandId != exceptCommandId &&
          _keymap.chordsFor(b.commandId).contains(c.normalized)) {
        return b.commandId;
      }
    }
    return null;
  }

  /// Komuta TEK kombinasyon atar; aynı kombinasyon başka komutlardaysa onlardan
  /// alınır (çakışma kalmaz). Geçersiz/güvensiz kombinasyonda `false`.
  bool assign(String commandId, String chord) {
    final c = Chord.tryParse(chord);
    if (c == null || !c.isGlobalSafe) return false;
    final next = {..._overrides};
    for (final other in {for (final b in _keymap.bindings) b.commandId}) {
      if (other == commandId) continue;
      final mine = _keymap.chordsFor(other);
      if (mine.contains(c.normalized)) {
        next[other] = [
          for (final m in mine)
            if (m != c.normalized) m,
        ];
      }
    }
    next[commandId] = [c.normalized];
    _overrides = next;
    _rebuild();
    _persistOverrides();
    return true;
  }

  /// Komutun atamasını kaldırır (varsayılan da devre dışı kalır).
  void unassign(String commandId) => setChords(commandId, const []);

  /// Komutu varsayılan atamasına döndürür.
  void reset(String commandId) {
    if (!_overrides.containsKey(commandId)) return;
    _overrides = {..._overrides}..remove(commandId);
    _rebuild();
    _persistOverrides();
  }

  void resetAll() {
    if (_overrides.isEmpty) return;
    _overrides = {};
    _rebuild();
    _persistOverrides();
  }

  /// Çalıştırılan komutu "son kullanılanlar" başına alır.
  void recordUsed(String commandId) {
    if (_recents.isNotEmpty && _recents.first == commandId) return;
    _recents = [
      commandId,
      ..._recents.where((r) => r != commandId),
    ].take(maxRecents).toList();
    notifyListeners();
    _persist((p) => p.setStringList(recentsKey, _recents));
  }

  void _rebuild() {
    _keymap = Keymap.build(overrides: _overrides);
    notifyListeners();
  }

  void _persistOverrides() =>
      _persist((p) => p.setString(overridesKey, encodeKeyOverrides(_overrides)));

  void _persist(Future<bool> Function(SharedPreferences p) write) {
    SharedPreferences.getInstance().then(write).catchError((_) => false);
  }
}
