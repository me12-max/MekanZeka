import 'package:flutter_test/flutter_test.dart';
import 'package:mekanzeka_app/editor/editor_controller.dart';
import 'package:mekanzeka_app/application/services/workspace_service.dart';
import 'package:mekanzeka_app/editor/editor_document.dart';

void main() {
  group('EditorController', () {
    test('setContent marks dirty and supports undo', () {
      final doc = EditorDocument(path: 'a.dart', content: 'hello');
      final c = EditorController(doc);
      expect(c.isDirty, false);

      c.setContent('hello world');
      expect(c.isDirty, true);
      expect(doc.content, 'hello world');

      expect(c.undo(), true);
      expect(doc.content, 'hello');
      expect(c.redo(), true);
      expect(doc.content, 'hello world');
    });

    test('markSaved clears dirty', () {
      final doc = EditorDocument(path: 'a.dart', content: 'x');
      final c = EditorController(doc);
      c.setContent('y');
      c.markSaved(workspaceVersion: '2');
      expect(c.isDirty, false);
      expect(doc.workspaceVersion, '2');
    });

    test('reloadFromExternal resets dirty and history', () {
      final doc = EditorDocument(
          path: 'a.dart', content: 'old', workspaceVersion: '1');
      final c = EditorController(doc);
      c.setContent('local');
      c.reloadFromExternal('disk', '3');
      expect(c.isDirty, false);
      expect(doc.content, 'disk');
      expect(doc.workspaceVersion, '3');
      expect(c.undo(), false);
    });
  });

  group('EditorController editör bağlantıları', () {
    test('undo/redo bağlı editöre yönlenir, bağ yoksa yığına düşer', () {
      final c = EditorController(EditorDocument(path: 'a.dart', content: 'x'));
      var undone = 0;
      c.undoHook = () {
        undone++;
        return true;
      };
      c.redoHook = () => false;
      expect(c.undo(), true);
      expect(undone, 1);
      expect(c.redo(), false);

      c.undoHook = null;
      c.redoHook = null;
      c.setContent('y');
      expect(c.undo(), true);
      expect(c.document.content, 'x');
    });

    test('flush bağlı editörü tetikler; bağ yoksa etkisizdir', () {
      final c = EditorController(EditorDocument(path: 'a.dart', content: 'x'));
      c.flush(); // hata vermemeli
      var flushed = false;
      c.flushHook = () => flushed = true;
      c.flush();
      expect(flushed, true);
    });

    test('recordHistory:false geri-al yığınına yazmaz', () {
      final c = EditorController(EditorDocument(path: 'a.dart', content: 'x'));
      c.setContent('y', recordHistory: false);
      expect(c.isDirty, true);
      expect(c.undo(), false);
    });
  });

  group('languageIdFor', () {
    test('yaygın uzantılar tanınır, bilinmeyen plaintext', () {
      expect(languageIdFor('src/a.py'), 'python');
      expect(languageIdFor('a/b.TS'), 'typescript');
      expect(languageIdFor('run.sh'), 'bash');
      expect(languageIdFor(r'C:\x\main.rs'), 'rust');
      expect(languageIdFor('Makefile'), 'plaintext');
      expect(languageIdFor('.gitignore'), 'plaintext');
      expect(languageIdFor('notes.txt'), 'plaintext');
    });
  });
}
