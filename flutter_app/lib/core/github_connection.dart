// ============================================================
// flutter_app/lib/core/github_connection.dart
//
// Bellekteki GitHub bağlantı durumu. `features/github` yazar,
// `application/` okur (katman kuralı: application → features import etmez).
// ============================================================

class GithubConnection {
  GithubConnection._();

  /// Rust'a başarıyla verilmiş repo ("sahip/ad"); bağlı değilse null.
  static String? repo;
}
