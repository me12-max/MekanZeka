// ============================================================
// AetherOS — GitHub bağlantısı
//
// Token yalnızca flutter_secure_storage'da saklanır; repo ve izinli
// dallar SharedPreferences'ta. Rust tarafı token'ı yalnızca bellekte
// tutar, bu yüzden her açılışta rehydrate() ile yeniden verilir.
// Mobil derleme akışı: agent gh_* araçlarıyla workflow tetikler ve
// sonucu okur (tetikleme her zaman Bekleyen Onaylar'a düşer).
// ============================================================

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/app_error.dart';
import '../../../core/app_log.dart';
import '../../../core/github_connection.dart';
import '../../../src/rust/api/bridge_api.dart' as bridge;

class GithubSavedConfig {
  final String repo;
  final List<String> branches;
  final bool hasToken;
  const GithubSavedConfig({
    required this.repo,
    required this.branches,
    required this.hasToken,
  });
}

class GithubService {
  static const _secure = FlutterSecureStorage();
  static const _kToken = 'github_token';
  static const _kRepo = 'github_repo';
  static const _kBranches = 'github_branches';

  /// "sahip/ad" doğrulaması (Rust `valid_repo` ile aynı kurallar).
  /// Geçerliyse null, değilse kullanıcıya gösterilecek hata.
  static String? validateRepo(String raw) {
    final v = raw.trim();
    final ok = RegExp(r'^[A-Za-z0-9._-]{1,100}/[A-Za-z0-9._-]{1,100}$')
            .hasMatch(v) &&
        !v.split('/').any((p) => p == '.' || p == '..');
    return ok ? null : "Repo 'sahip/ad' biçiminde olmalı";
  }

  /// "main, dev release" → ['main','dev','release'] (tekrarsız, sıralı).
  static List<String> parseBranches(String raw) {
    final out = <String>[];
    for (final p in raw.split(RegExp(r'[,\s]+'))) {
      final b = p.trim();
      if (b.isNotEmpty && !out.contains(b)) out.add(b);
    }
    return out;
  }

  static Future<GithubSavedConfig?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final repo = prefs.getString(_kRepo);
    if (repo == null || repo.isEmpty) return null;
    String? token;
    try {
      token = await _secure.read(key: _kToken);
    } catch (e) {
      AppLog.warn('GitHub token okunamadı', e);
    }
    return GithubSavedConfig(
      repo: repo,
      branches: prefs.getStringList(_kBranches) ?? const ['main'],
      hasToken: token != null && token.isNotEmpty,
    );
  }

  /// Rust'a önce verir (geçersizse hata fırlatır, hiçbir şey kaydedilmez),
  /// sonra kalıcı hâle getirir. [token] boşsa kayıtlı token korunur.
  static Future<void> save({
    required String repo,
    String? token,
    required List<String> branches,
  }) async {
    final repoError = validateRepo(repo);
    if (repoError != null) throw AetherValidationException(repoError);
    if (branches.isEmpty) {
      throw const AetherValidationException('En az bir izinli dal gerekli');
    }
    var effective = (token ?? '').trim();
    if (effective.isEmpty) {
      effective = (await _secure.read(key: _kToken)) ?? '';
    }
    if (effective.isEmpty) {
      throw const AetherValidationException('GitHub token gerekli');
    }
    await bridge.setGithubConfig(
      repo: repo.trim(),
      token: effective,
      allowedBranches: branches,
    );
    GithubConnection.repo = repo.trim();
    await _secure.write(key: _kToken, value: effective);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRepo, repo.trim());
    await prefs.setStringList(_kBranches, branches);
  }

  static Future<void> clear() async {
    await bridge.clearGithubConfig();
    GithubConnection.repo = null;
    await _secure.delete(key: _kToken);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kRepo);
    await prefs.remove(_kBranches);
  }

  /// Açılışta (Rust runtime hazır olduktan sonra) çağrılır; hata
  /// uygulamanın açılmasını engellemez.
  static Future<void> rehydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final repo = prefs.getString(_kRepo);
      final token = await _secure.read(key: _kToken);
      if (repo == null || token == null || token.isEmpty) return;
      await bridge.setGithubConfig(
        repo: repo,
        token: token,
        allowedBranches: prefs.getStringList(_kBranches) ?? const ['main'],
      );
      GithubConnection.repo = repo;
    } catch (e) {
      AppLog.warn('GitHub bağlantısı yüklenemedi', e);
    }
  }

  /// "Bağlantıyı test et" → tek satır özet (hata fırlatırsa mesajı gösterin).
  static Future<String> test() => bridge.testGithubConnection();
}
