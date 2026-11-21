import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/commands/built_in_commands.dart';
import 'package:mekanzeka_app/commands/keybinding.dart';
import 'package:mekanzeka_app/commands/keymap.dart';
import 'package:mekanzeka_app/ui/shell/mekan_workbench.dart';

void main() {
  Map<ShortcutActivator, VoidCallback> bindings(List<String> ran) =>
      workbenchShortcutBindings(
        run: ran.add,
        onEscapeOverlay: () {},
      );

  void fire(Map<ShortcutActivator, VoidCallback> b, SingleActivator a) {
    final entry = b.entries.firstWhere(
      (e) =>
          e.key is SingleActivator &&
          (e.key as SingleActivator).trigger == a.trigger &&
          (e.key as SingleActivator).control == a.control &&
          (e.key as SingleActivator).meta == a.meta &&
          (e.key as SingleActivator).alt == a.alt &&
          (e.key as SingleActivator).shift == a.shift,
    );
    entry.value();
  }

  test('F12 tanıma gider, ctrl+alt+i sembol bilgisini, ctrl+shift+m sorunları açar',
      () {
    final ran = <String>[];
    final b = bindings(ran);
    fire(b, const SingleActivator(LogicalKeyboardKey.f12));
    fire(b,
        const SingleActivator(LogicalKeyboardKey.keyI, control: true, alt: true));
    fire(b,
        const SingleActivator(LogicalKeyboardKey.keyM, meta: true, shift: true));
    expect(ran, [
      'editor.goToDefinition',
      'editor.showHover',
      'workbench.openProblems',
    ]);
  });

  test('F8 sonraki, Shift+F8 önceki soruna gider', () {
    final ran = <String>[];
    final b = bindings(ran);
    fire(b, const SingleActivator(LogicalKeyboardKey.f8));
    fire(b, const SingleActivator(LogicalKeyboardKey.f8, shift: true));
    expect(ran, ['editor.nextProblem', 'editor.prevProblem']);
  });

  test('Ctrl+S ve Cmd+S kaydeder; Esc kaplamayı kapatır', () {
    final ran = <String>[];
    var esc = 0;
    final b = workbenchShortcutBindings(run: ran.add, onEscapeOverlay: () => esc++);
    fire(b, const SingleActivator(LogicalKeyboardKey.keyS, control: true));
    fire(b, const SingleActivator(LogicalKeyboardKey.keyS, meta: true));
    b[const SingleActivator(LogicalKeyboardKey.escape)]!();
    expect(ran, ['editor.save', 'editor.save']);
    expect(esc, 1);
  });

  test('kullanıcı ataması bağlamaya yansır, eski kısayol çalışmaz', () {
    final ran = <String>[];
    final b = workbenchShortcutBindings(
      run: ran.add,
      onEscapeOverlay: () {},
      keymap: Keymap.build(overrides: {'editor.save': ['ctrl+alt+s']}),
    );
    fire(b, const SingleActivator(LogicalKeyboardKey.keyS, control: true, alt: true));
    expect(ran, ['editor.save']);
    expect(
      b.keys.whereType<SingleActivator>().where((a) =>
          a.trigger == LogicalKeyboardKey.keyS && a.control && !a.alt),
      isEmpty,
    );
  });

  test('her varsayılan tuş atamasının komutu kayıtlıdır', () {
    final ids = builtInCommands().map((c) => c.id).toSet();
    for (final k in DefaultKeybindings.all) {
      expect(ids, contains(k.commandId), reason: k.commandId);
    }
  });
}
