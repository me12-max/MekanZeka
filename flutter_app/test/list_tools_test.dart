import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mekanzeka_app/state/bulk.dart';
import 'package:mekanzeka_app/state/list_query.dart';
import 'package:mekanzeka_app/state/list_tools.dart';
import 'package:mekanzeka_app/state/saved_views.dart';
import 'package:mekanzeka_app/state/selection.dart';

class _Item {
  const _Item(this.id, this.status, this.time, [this.text = '']);
  final String id;
  final String status;
  final int time;
  final String text;
}

const _items = [
  _Item('a1', 'failed', 10, 'disk dolu'),
  _Item('b2', 'running', 30, 'derleme'),
  _Item('c3', 'failed', 20, 'ağ zaman aşımı'),
  _Item('d4', 'completed', 40, 'Derleme tamam'),
];

List<_Item> run(ListQuery q) => applyListQuery<_Item>(
      _items,
      q,
      matches: (i, f) => f == 'all' || i.status == f,
      searchText: (i) => '${i.id} ${i.status} ${i.text}',
      time: (i) => i.time,
      status: (i) => i.status,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('applyListQuery', () {
    test('varsayılan: en yeni başta, hepsi', () {
      expect(run(const ListQuery()).map((e) => e.id), ['d4', 'b2', 'c3', 'a1']);
    });

    test('süzgeç + sıralama', () {
      expect(run(const ListQuery(filter: 'failed')).map((e) => e.id),
          ['c3', 'a1']);
      expect(
          run(const ListQuery(filter: 'failed', sort: ListSort.oldest))
              .map((e) => e.id),
          ['a1', 'c3']);
    });

    test('metin: sözcüklerin hepsi geçmeli, büyük/küçük harf duyarsız', () {
      expect(run(const ListQuery(text: 'derleme')).map((e) => e.id),
          ['d4', 'b2']);
      expect(run(const ListQuery(text: 'DERLEME tamam')).map((e) => e.id),
          ['d4']);
      expect(run(const ListQuery(text: 'yok böyle')), isEmpty);
    });

    test('duruma göre: durum adı, eşitte en yeni', () {
      final r = run(const ListQuery(sort: ListSort.status));
      expect(r.map((e) => e.status),
          ['completed', 'failed', 'failed', 'running']);
      expect(r[1].id, 'c3'); // failed içinde yeni olan önce
    });

    test('giriş listesini değiştirmez', () {
      final before = _items.map((e) => e.id).toList();
      run(const ListQuery(sort: ListSort.oldest));
      expect(_items.map((e) => e.id), before);
    });
  });

  group('ListQuery', () {
    test('JSON gidiş-dönüş; bozuk girdide varsayılan', () {
      const q = ListQuery(filter: 'failed', text: 'x', sort: ListSort.oldest);
      expect(ListQuery.fromJson(q.toJson()), q);
      final bad = ListQuery.fromJson({'filter': 5, 'text': null, 'sort': 'zzz'});
      expect(bad.isDefault, isTrue);
    });

    test('eşitlik baştaki/sondaki boşluğu yok sayar', () {
      expect(const ListQuery(text: ' a '), const ListQuery(text: 'a'));
      expect(const ListQuery(text: ' a ').hashCode,
          const ListQuery(text: 'a').hashCode);
    });
  });

  group('SavedViewsStore', () {
    test('kaydet, aynı adı (harf duyarsız) değiştir, sil; kalıcı', () async {
      final s = SavedViewsStore('t');
      await s.save(const SavedView('Hatalar', ListQuery(filter: 'failed')));
      await s.save(const SavedView('Yeni', ListQuery(text: 'x')));
      final v = await s.save(
          const SavedView('hatalar', ListQuery(filter: 'failed', sort: ListSort.oldest)));
      expect(v.map((e) => e.name), ['hatalar', 'Yeni']);
      expect(v.first.query.sort, ListSort.oldest);

      final again = await SavedViewsStore('t').load();
      expect(again.map((e) => e.name), ['hatalar', 'Yeni']);
      expect((await s.remove('Yeni')).map((e) => e.name), ['hatalar']);
    });

    test('ekranlar birbirinden bağımsız; sınır uygulanır; boş ad yok sayılır',
        () async {
      await SavedViewsStore('a').save(const SavedView('x', ListQuery()));
      expect(await SavedViewsStore('b').load(), isEmpty);
      final s = SavedViewsStore('c', max: 2);
      for (final n in ['1', '2', '3']) {
        await s.save(SavedView(n, const ListQuery()));
      }
      expect((await s.load()).map((e) => e.name), ['3', '2']);
      expect((await s.save(const SavedView('  ', ListQuery()))).length, 2);
    });

    test('bozuk JSON boş liste döner', () async {
      SharedPreferences.setMockInitialValues({'mekan.views.z': '{bozuk'});
      expect(await SavedViewsStore('z').load(), isEmpty);
    });
  });

  group('SelectionController', () {
    test('seçim modu: ilk seçimle açılır, son bırakılınca kapanır', () {
      final s = SelectionController();
      expect(s.active, isFalse);
      s.toggle('a');
      expect(s.active, isTrue);
      s.toggle('b');
      s.toggle('a');
      expect(s.ids, {'b'});
      s.toggle('b');
      expect(s.active, isFalse);
    });

    test('selectAll ve prune; değişmezse bildirmez', () {
      final s = SelectionController();
      var n = 0;
      s.addListener(() => n++);
      s.selectAll(['a', 'b', 'c']);
      expect(s.count, 3);
      s.selectAll(['a']);
      expect(n, 1);
      s.prune(['a', 'c', 'z']);
      expect(s.ids, {'a', 'c'});
      s.prune(['a', 'c']);
      expect(n, 2);
      s.clear();
      s.clear();
      expect(n, 3);
    });
  });

  group('ListToolsController', () {
    test('sorgu değişince seçim temizlenir; aynı sorgu bildirmez', () async {
      final t = ListToolsController(scope: 'x');
      var n = 0;
      t.addListener(() => n++);
      t.selection.toggle('a');
      t.setFilter('failed');
      expect(t.selection.active, isFalse);
      expect(n, 1);
      t.setFilter('failed');
      expect(n, 1);
      t.dispose();
    });

    test('görünüm kaydet/uygula/sil ve etkin ad', () async {
      final t = ListToolsController(scope: 'v');
      t.setFilter('failed');
      t.setSort(ListSort.oldest);
      await t.saveCurrent('Eski hatalar');
      expect(t.activeViewName, 'Eski hatalar');
      t.reset();
      expect(t.activeViewName, isNull);
      t.applyView(t.views.single);
      expect(t.query.filter, 'failed');
      expect(t.activeViewName, 'Eski hatalar');
      await t.deleteView('Eski hatalar');
      expect(t.views, isEmpty);
      t.dispose();
    });

    test('dispose sonrası load tamamlanırsa hata atmaz', () async {
      final t = ListToolsController(scope: 'd');
      final f = t.load();
      t.dispose();
      await f;
    });
  });

  group('runBulk', () {
    test('yapıldı / atlandı / hata sayılır; hata diğerlerini durdurmaz',
        () async {
      final r = await runBulk<int>([1, 2, 3, 4], (i) async {
        if (i == 2) return false;
        if (i == 3) throw StateError('x');
        return true;
      });
      expect(r.done, 2);
      expect(r.skipped, 1);
      expect(r.failed, 1);
      expect(r.hasFailures, isTrue);
      expect(r.summary('iptal edildi', noun: 'görev'),
          '2 görev iptal edildi · 1 atlandı · 1 hata');
    });

    test('hepsi başarılıysa özet yalın', () async {
      final r = await runBulk<int>([1, 2], (_) async => true);
      expect(r.summary('silindi'), '2 öğe silindi');
    });

    test('sırayla çalışır', () async {
      final order = <int>[];
      await runBulk<int>([1, 2, 3], (i) async {
        await Future<void>.delayed(Duration(milliseconds: 4 - i));
        order.add(i);
        return true;
      });
      expect(order, [1, 2, 3]);
    });
  });
}
