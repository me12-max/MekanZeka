/// Liste ekranları (Task / Agent / Workflow) için ortak, saf sorgu modeli:
/// durum süzgeci + serbest metin araması + sıralama.
library;

enum ListSort {
  newest('En yeni'),
  oldest('En eski'),
  status('Duruma göre');

  const ListSort(this.label);
  final String label;
}

class ListQuery {
  const ListQuery({
    this.filter = 'all',
    this.text = '',
    this.sort = ListSort.newest,
  });

  /// Ekrana özgü süzgeç kimliği ("all", "active", "failed", …).
  final String filter;
  final String text;
  final ListSort sort;

  bool get isDefault =>
      filter == 'all' && text.trim().isEmpty && sort == ListSort.newest;

  ListQuery copyWith({String? filter, String? text, ListSort? sort}) =>
      ListQuery(
        filter: filter ?? this.filter,
        text: text ?? this.text,
        sort: sort ?? this.sort,
      );

  Map<String, Object?> toJson() =>
      {'filter': filter, 'text': text, 'sort': sort.name};

  /// Bozuk / eksik alanlarda varsayılana düşer (eski sürümle uyumlu).
  factory ListQuery.fromJson(Map<dynamic, dynamic> j) {
    final f = j['filter'];
    final t = j['text'];
    final s = j['sort'];
    return ListQuery(
      filter: f is String && f.isNotEmpty ? f : 'all',
      text: t is String ? t : '',
      sort: ListSort.values.firstWhere(
        (e) => e.name == s,
        orElse: () => ListSort.newest,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ListQuery &&
      other.filter == filter &&
      other.text.trim() == text.trim() &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(filter, text.trim(), sort);
}

/// [items]'a [q]'yu uygular. Metin: boşlukla ayrılmış her sözcük (büyük/küçük
/// harf duyarsız) [searchText] içinde geçmeli. Giriş listesi değiştirilmez.
List<T> applyListQuery<T>(
  Iterable<T> items,
  ListQuery q, {
  required bool Function(T item, String filter) matches,
  required String Function(T item) searchText,
  required int Function(T item) time,
  required String Function(T item) status,
}) {
  final tokens = q.text
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((e) => e.isNotEmpty)
      .toList();
  final out = [
    for (final i in items)
      if (matches(i, q.filter) &&
          (tokens.isEmpty ||
              () {
                final hay = searchText(i).toLowerCase();
                return tokens.every(hay.contains);
              }()))
        i,
  ];
  int newest(T a, T b) => time(b).compareTo(time(a));
  switch (q.sort) {
    case ListSort.newest:
      out.sort(newest);
    case ListSort.oldest:
      out.sort((a, b) => time(a).compareTo(time(b)));
    case ListSort.status:
      out.sort((a, b) {
        final c = status(a).compareTo(status(b));
        return c != 0 ? c : newest(a, b);
      });
  }
  return out;
}
