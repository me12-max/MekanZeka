import 'package:mekanzeka_app/editor/editor_document.dart';
import 'package:mekanzeka_app/features/settings/presentation/backup_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('applyEdit sürümü artırır', () {
    final d = EditorDocument(path: 'a.txt', content: 'abc');
    d.applyEdit(const EditorEdit(
      range: EditorRange(
        start: EditorPosition(line: 0, column: 3, offset: 3),
        end: EditorPosition(line: 0, column: 3, offset: 3),
      ),
      text: 'd',
    ));
    expect(d.version, '2');
  });

  test('markSaved(savedContent) yazma sırasında yazılanı kirli bırakır', () {
    final d = EditorDocument(path: 'a.txt', content: 'abc');
    final snapshot = d.content;
    d.content = 'abcX'; // yazma sürerken yazıldı
    d.markSaved(newWorkspaceVersion: '2', savedContent: snapshot);
    expect(d.isDirty, isTrue);
    d.markSaved(newWorkspaceVersion: '3');
    expect(d.isDirty, isFalse);
  });

  test('isValidModuleHash yol kaçışını reddeder', () {
    expect(isValidModuleHash('a' * 64), isTrue);
    expect(isValidModuleHash('../../etc/passwd'), isFalse);
    expect(isValidModuleHash('A' * 64), isFalse);
  });
}
