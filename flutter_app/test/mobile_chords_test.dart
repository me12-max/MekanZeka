import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/commands/built_in_commands.dart';
import 'package:mekanzeka_app/commands/mobile_chords.dart';
import 'package:mekanzeka_app/editor/editor_actions.dart';
import 'package:mekanzeka_app/editor/editor_controller.dart';
import 'package:mekanzeka_app/editor/editor_document.dart';

void main() {
  final ids = builtInCommands().map((c) => c.id).toSet();

  test('her mobil kısayolun komutu kayıtlıdır', () {
    for (final m in MobileModifier.values) {
      for (final c in MobileChords.of(m)) {
        final id = c.commandId;
        if (id != null) expect(ids, contains(id), reason: '${m.name} ${c.key}');
      }
    }
  });

  test('her grupta tuşlar benzersizdir ve gruplar boş değildir', () {
    for (final m in MobileModifier.values) {
      final list = MobileChords.of(m);
      expect(list, isNotEmpty, reason: m.name);
      final keys = list.map((c) => c.key).toList();
      expect(keys.toSet().length, keys.length, reason: m.name);
    }
  });

  test('EditorController: kanca yokken false, varken iletir', () {
    final c = EditorController(EditorDocument(path: 'a.txt', content: ''));
    expect(c.insertAtCursor('{'), isFalse);
    expect(c.runAction(EditorAction.indent), isFalse);

    final inserted = <String>[];
    final actions = <EditorAction>[];
    c.insertHook = inserted.add;
    c.actionHook = (a) {
      actions.add(a);
      return a != EditorAction.redo;
    };
    expect(c.insertAtCursor('()'), isTrue);
    expect(c.runAction(EditorAction.undo), isTrue);
    expect(c.runAction(EditorAction.redo), isFalse);
    expect(inserted, ['()']);
    expect(actions, [EditorAction.undo, EditorAction.redo]);
  });
}
