import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mekanzeka_app/commands/chord.dart';
import 'package:mekanzeka_app/commands/keymap_controller.dart';

Future<void> settle() async {
  for (var i = 0; i < 3; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('setChords geçerliyi kaydeder, geçersizi reddeder', () async {
    final k = KeymapController();
    expect(k.setChords('editor.save', ['ctrl+alt+s']), isTrue);
    expect(k.keymap.chordsFor('editor.save'), ['ctrl+alt+s']);
    expect(k.isCustomized('editor.save'), isTrue);
    expect(k.setChords('editor.save', ['p']), isFalse);
    expect(k.keymap.chordsFor('editor.save'), ['ctrl+alt+s']); // değişmedi
  });

  test('kalıcılık: yeni örnek load ile aynı atamaları görür', () async {
    final a = KeymapController();
    a.setChords('editor.save', ['ctrl+alt+s']);
    a.recordUsed('editor.save');
    await settle();
    final b = KeymapController();
    await b.load();
    expect(b.keymap.commandFor(Chord.tryParse('ctrl+alt+s')!), 'editor.save');
    expect(b.recents, ['editor.save']);
  });

  test('reset ve resetAll varsayılana döner', () async {
    final k = KeymapController();
    k.setChords('editor.save', ['ctrl+alt+s']);
    k.reset('editor.save');
    expect(k.keymap.chordsFor('editor.save'), ['ctrl+s']);
    k.setChords('editor.save', []);
    k.setChords('editor.closeTab', ['ctrl+alt+w']);
    k.resetAll();
    expect(k.overrides, isEmpty);
    expect(k.keymap.chordsFor('editor.closeTab'), ['ctrl+w']);
  });

  test('recents: en yeni başta, tekrarsız, sınırlı', () {
    final k = KeymapController(maxRecents: 3);
    for (final id in ['a', 'b', 'c', 'a', 'd']) {
      k.recordUsed(id);
    }
    expect(k.recents, ['d', 'a', 'c']);
  });

  test('dispose sonrası yükleme tamamlanırsa hata atmaz', () async {
    final k = KeymapController();
    final f = k.load();
    k.dispose();
    await f;
  });

  test('assign: çakışan kombinasyon diğer komuttan alınır', () {
    final k = KeymapController();
    expect(k.conflictFor('ctrl+w', exceptCommandId: 'editor.save'), 'editor.closeTab');
    expect(k.assign('editor.save', 'ctrl+w'), isTrue);
    expect(k.keymap.chordsFor('editor.save'), ['ctrl+w']);
    expect(k.keymap.chordsFor('editor.closeTab'), isEmpty);
    expect(k.keymap.conflicts, isEmpty);
  });

  test('assign geçersiz/güvensiz/Esc kombinasyonu reddeder; unassign boşaltır', () {
    final k = KeymapController();
    expect(k.assign('editor.save', 'p'), isFalse);
    expect(k.assign('editor.save', 'escape'), isFalse);
    expect(k.assign('editor.save', 'zzz'), isFalse);
    k.unassign('editor.save');
    expect(k.keymap.chordsFor('editor.save'), isEmpty);
  });
}
