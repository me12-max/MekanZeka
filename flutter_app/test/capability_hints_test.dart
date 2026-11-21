import 'package:mekanzeka_app/agent/capability_hints.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = {'terminal_execution', 'workspace_read', 'workspace_write'};

  test('silme fiili + yetki kapalı → workspace_mutate önerilir', () {
    expect(missingCapabilitiesFor('b.txt sil', base), ['workspace_mutate']);
    expect(missingCapabilitiesFor('b.txt SİL', base), ['workspace_mutate']);
    expect(missingCapabilitiesFor('delete b.txt', base), ['workspace_mutate']);
  });

  test('yetki açıksa ya da fiil yoksa öneri yok', () {
    expect(missingCapabilitiesFor('b.txt sil', {...base, 'workspace_mutate'}),
        isEmpty);
    expect(missingCapabilitiesFor('README oku', base), isEmpty);
    expect(missingCapabilitiesFor('', base), isEmpty);
  });

  test('yazma fiili + yazma yetkisi kapalı → workspace_write', () {
    expect(missingCapabilitiesFor('a.txt oluştur', {'workspace_read'}),
        ['workspace_write']);
  });

  test('kullanıcının örneği: yalnızca silme yetkisi eksik', () {
    const goal = 'b.txt oluştur\nekteki dosyanın 17 satırını b.txt içine yaz\n'
        'w.rs oluştur\nb.txt içeriğini w.rs ye aktar\nb.txt sil';
    expect(missingCapabilitiesFor(goal, base), ['workspace_mutate']);
  });
}
