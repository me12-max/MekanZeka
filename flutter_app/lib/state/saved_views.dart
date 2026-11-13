import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_log.dart';
import 'list_query.dart';

/// Adlandırılmış, kalıcı sorgu ("Hatalı görevler · en eski").
class SavedView {
  const SavedView(this.name, this.query);
  final String name;
  final ListQuery query;

  Map<String, Object?> toJson() => {'name': name, 'query': query.toJson()};

  static SavedView? tryFromJson(Object? j) {
    if (j is! Map) return null;
    final n = j['name'];
    final q = j['query'];
    if (n is! String || n.trim().isEmpty || q is! Map) return null;
    return SavedView(n, ListQuery.fromJson(q));
  }
}

/// Ekran başına kayıtlı görünümler (SharedPreferences). Depolama hataları
/// sessizce yutulur; çağıran güncel listeyi yine alır.
class SavedViewsStore {
  SavedViewsStore(this.scope, {this.max = 12});

  final String scope;
  final int max;

  String get _key => 'aether.views.$scope';

  Future<List<SavedView>> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return [
        for (final e in list)
          if (SavedView.tryFromJson(e) case final v?) v,
      ];
    } catch (_) {
      return [];
    }
  }

  /// Aynı adlı (büyük/küçük harf duyarsız) görünümün yerine geçer; en yeni başta.
  Future<List<SavedView>> save(SavedView view) async {
    final name = view.name.trim();
    if (name.isEmpty) return load();
    final cur = await load();
    final next = [
      SavedView(name, view.query),
      for (final v in cur)
        if (v.name.toLowerCase() != name.toLowerCase()) v,
    ].take(max).toList();
    return _write(next);
  }

  Future<List<SavedView>> remove(String name) async {
    final next = [
      for (final v in await load())
        if (v.name != name) v,
    ];
    return _write(next);
  }

  Future<List<SavedView>> _write(List<SavedView> v) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode([for (final e in v) e.toJson()]));
    } catch (e, st) {
      // Kayıt başarısız olsa da bellekteki liste döner; kullanıcı kaybı loglanır.
      AppLog.warn('Kayıtlı görünümler yazılamadı', e, st);
    }
    return v;
  }
}
