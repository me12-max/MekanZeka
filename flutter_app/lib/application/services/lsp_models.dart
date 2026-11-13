/// `.yoza/lsp.json` içindeki bir sunucu tanımı (başlatmadan önce gösterilir).
class LspConfigEntry {
  const LspConfigEntry({
    required this.name,
    required this.commandLine,
    required this.languages,
  });

  final String name;

  /// Çalıştırılacak tam komut satırı (komut + argümanlar).
  final String commandLine;
  final List<String> languages;
}

/// Bir dil sunucusunun başlatma sonucu.
class LspStartResult {
  const LspStartResult({
    required this.name,
    required this.ok,
    required this.detail,
  });

  final String name;
  final bool ok;

  /// Başarıda diller, hatada açıklama.
  final String detail;
}

/// Dil sunucusunun gösterdiği konum (1 tabanlı satır/sütun).
class LspLocation {
  const LspLocation({
    required this.path,
    required this.line,
    required this.column,
  });

  final String path;
  final int line;
  final int column;
}

/// Tamamlama önerisi.
class LspCompletion {
  const LspCompletion({required this.label, this.detail, this.insertText});

  final String label;
  final String? detail;
  final String? insertText;
}
