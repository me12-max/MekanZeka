import 'dart:convert';

import 'chord.dart';
import 'keybinding.dart';

/// Varsayılan atamalar + kullanıcı özelleştirmelerinden çözülmüş TEK tuş haritası.
///
/// Kısayol bağlama, komut paleti ve (ileride) tuş atama ekranı hep bunu okur;
/// böylece "tabloda var ama çalışmıyor" ya da tersi sapmalar olamaz.
///
/// Özelleştirme anlamı: `overrides[komut]` varsa o komutun TÜM varsayılan
/// atamalarını değiştirir; boş liste "atamasız" demektir.
class Keymap {
  Keymap._(this.bindings, this.conflicts);

  /// Etkin atamalar (çözülmüş, sıralı).
  final List<Keybinding> bindings;

  /// Aynı kombinasyona birden çok komut atanmışsa: kombinasyon → komut kimlikleri.
  /// Bağlama sırasında sonuncu kazanır; arayüz bunu kullanıcıya göstermelidir.
  final Map<String, List<String>> conflicts;

  factory Keymap.build({
    Map<String, List<String>> overrides = const {},
    List<Keybinding> defaults = DefaultKeybindings.all,
  }) {
    final out = <Keybinding>[
      for (final d in defaults)
        if (!overrides.containsKey(d.commandId)) d,
    ];
    overrides.forEach((id, chords) {
      for (final c in chords) {
        final p = Chord.tryParse(c);
        // Geçersiz ya da yazmayı bozacak (değiştiricisiz harf) atamalar yok sayılır.
        if (p == null || !p.isGlobalSafe) continue;
        out.add(Keybinding(commandId: id, chord: p.normalized));
      }
    });

    final byChord = <String, List<String>>{};
    for (final b in out) {
      final key = Chord.tryParse(b.chord)?.normalized ?? b.chord;
      final l = byChord.putIfAbsent(key, () => []);
      if (!l.contains(b.commandId)) l.add(b.commandId);
    }
    return Keymap._(
      List.unmodifiable(out),
      {
        for (final e in byChord.entries)
          if (e.value.length > 1) e.key: List.unmodifiable(e.value),
      },
    );
  }

  /// Komutun etkin kombinasyonları (kanonik, ctrl biçimi).
  List<String> chordsFor(String commandId) => [
        for (final b in bindings)
          if (b.commandId == commandId)
            Chord.tryParse(b.chord)?.normalized ?? b.chord,
      ];

  /// Verilen kombinasyona (ctrl biçimi) atanmış komut; yoksa `null`.
  String? commandFor(Chord chord) {
    String? found;
    for (final b in bindings) {
      if (Chord.tryParse(b.chord) == chord) found = b.commandId; // sonuncu kazanır
    }
    return found;
  }

  /// Komutun ilk kombinasyonu, platforma göre yazılmış ("Ctrl+B" / "⌘B").
  String? displayFor(String commandId, {required bool isMac}) {
    for (final b in bindings) {
      if (b.commandId != commandId) continue;
      final c = Chord.tryParse(b.chordFor(isMac: isMac));
      if (c != null) return c.display(isMac: isMac);
    }
    return null;
  }

  /// Bağlanacak tüm kombinasyonlar: her atama için hem Windows/Linux hem macOS
  /// biçimi (eskiden elle yazılan haritadaki gibi), yinelenenler atılmış.
  List<({Chord chord, String commandId})> activators() {
    // Aynı kombinasyonda sonuncu atama kazanır (kullanıcı özelleştirmesi sonda).
    final byChord = <String, ({Chord chord, String commandId})>{};
    for (final b in bindings) {
      for (final isMac in const [false, true]) {
        final c = Chord.tryParse(b.chordFor(isMac: isMac));
        if (c == null) continue;
        byChord[c.normalized] = (chord: c, commandId: b.commandId);
      }
    }
    return byChord.values.toList();
  }
}

/// Özelleştirmelerin JSON gösterimi (SharedPreferences'ta tutulur).
String encodeKeyOverrides(Map<String, List<String>> overrides) =>
    jsonEncode(overrides);

/// Bozuk / beklenmeyen girdide boş harita döner; geçerli kısmı korur.
Map<String, List<String>> decodeKeyOverrides(String? json) {
  if (json == null || json.isEmpty) return {};
  try {
    final raw = jsonDecode(json);
    if (raw is! Map) return {};
    final out = <String, List<String>>{};
    raw.forEach((k, v) {
      if (k is String && v is List) {
        out[k] = [for (final c in v) if (c is String) c];
      }
    });
    return out;
  } catch (_) {
    return {};
  }
}
