import 'package:flutter/foundation.dart';

/// Çoklu seçim: bir veya daha fazla öğe seçiliyse "seçim modu" etkindir;
/// son öğe bırakılınca mod kendiliğinden kapanır.
class SelectionController extends ChangeNotifier {
  final Set<String> _ids = {};

  Set<String> get ids => Set.unmodifiable(_ids);
  int get count => _ids.length;
  bool get active => _ids.isNotEmpty;
  bool contains(String id) => _ids.contains(id);

  void toggle(String id) {
    if (!_ids.add(id)) _ids.remove(id);
    notifyListeners();
  }

  void selectAll(Iterable<String> all) {
    final before = _ids.length;
    _ids.addAll(all);
    if (_ids.length != before) notifyListeners();
  }

  void clear() {
    if (_ids.isEmpty) return;
    _ids.clear();
    notifyListeners();
  }

  /// Artık listede olmayan (ör. yenilemeyle düşen) kimlikleri bırakır.
  void prune(Iterable<String> existing) {
    final keep = existing.toSet();
    final before = _ids.length;
    _ids.removeWhere((e) => !keep.contains(e));
    if (_ids.length != before) notifyListeners();
  }
}
