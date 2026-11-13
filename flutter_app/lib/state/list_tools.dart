import 'package:flutter/foundation.dart';

import 'list_query.dart';
import 'saved_views.dart';
import 'selection.dart';

/// Bir liste ekranının sorgusu + seçimi + kayıtlı görünümleri.
///
/// Süzgeç/metin/sıralama değişince seçim temizlenir: görünmeyen öğeler üzerinde
/// toplu işlem yapılmasın.
class ListToolsController extends ChangeNotifier {
  ListToolsController({
    required String scope,
    SavedViewsStore? store,
    ListQuery initial = const ListQuery(),
  })  : store = store ?? SavedViewsStore(scope),
        _query = initial;

  final SavedViewsStore store;
  final SelectionController selection = SelectionController();

  ListQuery _query;
  List<SavedView> _views = const [];
  bool _disposed = false;

  ListQuery get query => _query;
  List<SavedView> get views => _views;

  /// Geçerli sorguyla birebir aynı olan kayıtlı görünümün adı.
  String? get activeViewName {
    for (final v in _views) {
      if (v.query == _query) return v.name;
    }
    return null;
  }

  Future<void> load() async {
    final v = await store.load();
    if (_disposed) return;
    _views = v;
    notifyListeners();
  }

  void setFilter(String f) => _set(_query.copyWith(filter: f));
  void setText(String t) => _set(_query.copyWith(text: t));
  void setSort(ListSort s) => _set(_query.copyWith(sort: s));
  void applyView(SavedView v) => _set(v.query);
  void reset() => _set(const ListQuery());

  Future<void> saveCurrent(String name) async {
    final v = await store.save(SavedView(name, _query));
    if (_disposed) return;
    _views = v;
    notifyListeners();
  }

  Future<void> deleteView(String name) async {
    final v = await store.remove(name);
    if (_disposed) return;
    _views = v;
    notifyListeners();
  }

  void _set(ListQuery q) {
    if (q == _query) return;
    _query = q;
    selection.clear();
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    selection.dispose();
    super.dispose();
  }
}
