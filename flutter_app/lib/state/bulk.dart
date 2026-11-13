/// Toplu işlem sonucu: kaç öğe yapıldı / atlandı / hata verdi.
class BulkResult {
  const BulkResult({this.done = 0, this.skipped = 0, this.errors = const []});

  final int done;

  /// İşlem gerekmeyen/uygulanamayan (ör. zaten bitmiş) öğeler.
  final int skipped;
  final List<String> errors;

  int get failed => errors.length;
  bool get hasFailures => errors.isNotEmpty;

  /// "3 görev iptal edildi · 1 atlandı · 1 hata".
  String summary(String doneLabel, {String noun = 'öğe'}) {
    final parts = <String>[
      '$done $noun $doneLabel',
      if (skipped > 0) '$skipped atlandı',
      if (failed > 0) '$failed hata',
    ];
    return parts.join(' · ');
  }
}

/// [action] her öğe için sırayla çalışır (sunucuyu boğmamak için paralel değil).
/// `true`: yapıldı · `false`: atlandı · istisna: hata (diğerleri sürer).
Future<BulkResult> runBulk<T>(
  Iterable<T> items,
  Future<bool> Function(T item) action,
) async {
  var done = 0;
  var skipped = 0;
  final errors = <String>[];
  for (final i in items) {
    try {
      if (await action(i)) {
        done++;
      } else {
        skipped++;
      }
    } catch (e) {
      errors.add('$e');
    }
  }
  return BulkResult(done: done, skipped: skipped, errors: errors);
}
