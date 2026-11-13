import '../state/problems_state.dart';

/// "Agent'a düzelttir" için hedef metni. Yalnızca o dosyadaki o soruna odaklanır;
/// agent'ın kapsamı genişletmemesi için açıkça sınırlar.
String fixPromptFor(ProblemItem p) {
  final loc = [
    p.path ?? '',
    if (p.line != null) '${p.line}${p.column != null ? ':${p.column}' : ''}',
  ].where((e) => e.isNotEmpty).join(':');
  final kind = p.severity == ProblemSeverity.error ? 'hatayı' : 'uyarıyı';
  return 'Şu $kind düzelt: $loc — ${p.message}\n'
      'Önce dosyayı oku, yalnızca bu sorunu gider; başka yerleri değiştirme. '
      'Düzeltmeden sonra get_diagnostics ile sorunun kalktığını doğrula.';
}
