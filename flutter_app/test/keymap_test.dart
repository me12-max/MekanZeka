import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/commands/chord.dart';
import 'package:mekanzeka_app/commands/keybinding.dart';
import 'package:mekanzeka_app/commands/keymap.dart';
import 'package:mekanzeka_app/ui/shell/keymap_activators.dart';

void main() {
  group('Chord', () {
    test('ayrıştırma ve kanonik biçim', () {
      expect(Chord.tryParse('Shift+Ctrl+P')!.normalized, 'ctrl+shift+p');
      expect(Chord.tryParse('cmd+s')!.normalized, 'meta+s');
      expect(Chord.tryParse('f12')!.normalized, 'f12');
      expect(Chord.tryParse('ctrl+\\')!.key, '\\');
    });

    test('geçersiz girdiler reddedilir', () {
      for (final bad in ['', 'ctrl+', '+p', 'ctrl+ctrl+p', 'foo+p', 'ctrl+f13', 'ctrl+pp']) {
        expect(Chord.tryParse(bad), isNull, reason: bad);
      }
    });

    test('global güvenlik: değiştiricisiz harf ve çıplak Esc yok, F tuşu var', () {
      expect(Chord.tryParse('p')!.isGlobalSafe, isFalse);
      expect(Chord.tryParse('shift+p')!.isGlobalSafe, isFalse);
      expect(Chord.tryParse('ctrl+p')!.isGlobalSafe, isTrue);
      expect(Chord.tryParse('f8')!.isGlobalSafe, isTrue);
      expect(Chord.tryParse('escape')!.isGlobalSafe, isFalse); // Esc ayrılmış
    });

    test('gösterim ve mac dönüşümü', () {
      final c = Chord.tryParse('ctrl+shift+p')!;
      expect(c.display(isMac: false), 'Ctrl+Shift+P');
      expect(c.toMac().display(isMac: true), '⇧⌘P');
      expect(Chord.tryParse('f12')!.display(isMac: false), 'F12');
      expect(Chord.tryParse('ctrl+left')!.display(isMac: false), 'Ctrl+←');
    });
  });

  group('Keymap', () {
    test('her varsayılan atama çözülür ve çakışma yoktur', () {
      final k = Keymap.build();
      expect(k.bindings.length, DefaultKeybindings.all.length);
      expect(k.conflicts, isEmpty);
      expect(k.displayFor('editor.save', isMac: false), 'Ctrl+S');
      expect(k.displayFor('editor.save', isMac: true), '⌘S');
    });

    test('özelleştirme varsayılanı değiştirir; boş liste atamayı kaldırır', () {
      final k = Keymap.build(overrides: {
        'editor.save': ['ctrl+alt+s'],
        'editor.closeTab': [],
      });
      expect(k.chordsFor('editor.save'), ['ctrl+alt+s']);
      expect(k.chordsFor('editor.closeTab'), isEmpty);
      expect(k.commandFor(Chord.tryParse('ctrl+s')!), isNull);
      expect(k.commandFor(Chord.tryParse('ctrl+alt+s')!), 'editor.save');
    });

    test('güvensiz / bozuk özelleştirmeler yok sayılır', () {
      final k = Keymap.build(overrides: {
        'editor.save': ['p', 'zzz'],
      });
      expect(k.chordsFor('editor.save'), isEmpty);
    });

    test('çakışma raporlanır, sonuncu kazanır', () {
      final k = Keymap.build(overrides: {
        'workbench.togglePanel': ['ctrl+b'],
      });
      expect(k.conflicts['ctrl+b'],
          containsAll(['workbench.toggleSidebar', 'workbench.togglePanel']));
      expect(k.commandFor(Chord.tryParse('ctrl+b')!), 'workbench.togglePanel');
      final act = k.activators().firstWhere((a) => a.chord.normalized == 'ctrl+b');
      expect(act.commandId, 'workbench.togglePanel');
    });

    test('activators hem ctrl hem meta biçimini üretir', () {
      final a = Keymap.build().activators().map((e) => e.chord.normalized).toSet();
      expect(a, containsAll(['ctrl+s', 'meta+s', 'f12', 'alt+z']));
    });

    test('JSON gidiş-dönüş ve bozuk girdi', () {
      final m = {'a': ['ctrl+x'], 'b': <String>[]};
      expect(decodeKeyOverrides(encodeKeyOverrides(m)), m);
      expect(decodeKeyOverrides('{bozuk'), isEmpty);
      expect(decodeKeyOverrides('[1,2]'), isEmpty);
      expect(decodeKeyOverrides(null), isEmpty);
    });
  });

  group('activatorFor', () {
    test('harf, F tuşu, noktalama ve değiştiriciler', () {
      final a = activatorFor(Chord.tryParse('ctrl+shift+p')!)!;
      expect(a.trigger, LogicalKeyboardKey.keyP);
      expect(a.control, isTrue);
      expect(a.shift, isTrue);
      expect(a.meta, isFalse);
      expect(activatorFor(Chord.tryParse('f8')!)!.trigger, LogicalKeyboardKey.f8);
      expect(activatorFor(Chord.tryParse('ctrl+\\')!)!.trigger,
          LogicalKeyboardKey.backslash);
      expect(activatorFor(Chord.tryParse('alt+z')!)!.alt, isTrue);
    });

    test('her varsayılan kombinasyon bir aktivatöre dönüşür', () {
      for (final a in Keymap.build().activators()) {
        expect(activatorFor(a.chord), isA<SingleActivator>(),
            reason: a.chord.normalized);
      }
    });
  });
}
