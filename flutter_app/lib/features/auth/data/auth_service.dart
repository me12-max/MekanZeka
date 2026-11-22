// ============================================================
// MekanZeka — Auth service (Google + GitHub + Guest)
//
// - Profile metadata → SharedPreferences
// - Tokens / id tokens → flutter_secure_storage only
// - No server; identity is local to the device for now
//
// Google: google_sign_in package
// GitHub: OAuth 2.0 Authorization Code + PKCE via flutter_appauth
//         (client id / redirect come from --dart-define)
// Guest:  local ephemeral identity, no network
// ============================================================

import 'dart:convert';

import 'package:flutter_appauth/flutter_appauth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/app_log.dart';
import '../domain/auth_user.dart';

/// Compile-time config (pass via --dart-define=... when building).
///
/// Example:
///   flutter run \
///     --dart-define=GITHUB_OAUTH_CLIENT_ID=Iv1.xxx \
///     --dart-define=GITHUB_OAUTH_REDIRECT_URI=com.mekanzeka.app://oauth/callback
class AuthConfig {
  /// GitHub OAuth App client id (public for mobile + PKCE).
  static const githubClientId = String.fromEnvironment(
    'GITHUB_OAUTH_CLIENT_ID',
    defaultValue: '',
  );

  /// Must match the callback URL registered on the GitHub OAuth App.
  /// Prefer a custom scheme for mobile, e.g. com.mekanzeka.app://oauth/callback
  static const githubRedirectUri = String.fromEnvironment(
    'GITHUB_OAUTH_REDIRECT_URI',
    defaultValue: 'com.mekanzeka.app://oauth/callback',
  );

  /// Optional Google serverClientId (Web client ID) if you need idToken
  /// verification later. Not required for basic mobile sign-in.
  static const googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  /// Google ile girişi açar. Google Cloud'da Android OAuth client'ı (paket adı +
  /// imza SHA-1) tanımlanmadan açılırsa giriş platform hatasıyla biter; bu yüzden
  /// varsayılan KAPALI. Açmak için: --dart-define=GOOGLE_SIGNIN_ENABLED=true
  static const googleEnabled = bool.fromEnvironment('GOOGLE_SIGNIN_ENABLED');

  static bool get googleConfigured => googleEnabled;

  static bool get githubConfigured => githubClientId.isNotEmpty;
}

class AuthService {
  AuthService({
    FlutterSecureStorage? secureStorage,
    GoogleSignIn? googleSignIn,
    FlutterAppAuth? appAuth,
  })  : _secure = secureStorage ?? const FlutterSecureStorage(),
        _google = googleSignIn ??
            GoogleSignIn(
              scopes: const ['email', 'profile'],
              serverClientId: AuthConfig.googleServerClientId.isEmpty
                  ? null
                  : AuthConfig.googleServerClientId,
            ),
        _appAuth = appAuth ?? const FlutterAppAuth();

  static const _kProfile = 'auth_profile_v1';
  static const _kAccessToken = 'auth_access_token_v1';
  static const _kIdToken = 'auth_id_token_v1';
  static const _kRefreshToken = 'auth_refresh_token_v1';
  static const _kProvider = 'auth_provider_v1';

  final FlutterSecureStorage _secure;
  final GoogleSignIn _google;
  final FlutterAppAuth _appAuth;

  // ── Restore ────────────────────────────────────────────────

  /// Load last session from disk (if any). Does not hit the network.
  Future<AuthUser?> restoreSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kProfile);
      if (raw == null || raw.isEmpty) return null;

      final map = jsonDecode(raw) as Map<String, dynamic>;
      final user = AuthUser.fromJson(map);

      // Guest has no tokens to validate.
      if (user.isGuest) {
        AppLog.info('Auth: guest session restored');
        return user;
      }

      // Ensure we still have a token for real providers.
      final token = await _secure.read(key: _kAccessToken);
      if (token == null || token.isEmpty) {
        AppLog.warn('Auth: profile present but token missing — clearing');
        await _clearLocal();
        return null;
      }

      AppLog.info('Auth: session restored (${user.provider.id})');
      return user;
    } catch (e, st) {
      AppLog.error('Auth: restore failed', e, st);
      return null;
    }
  }

  // ── Google ─────────────────────────────────────────────────

  Future<AuthUser> signInWithGoogle() async {
    if (!AuthConfig.googleConfigured) {
      throw AuthException(
        'Google girişi yapılandırılmamış. '
        'GOOGLE_SIGNIN_ENABLED=true dart-define ile açılmalı.',
      );
    }

    AppLog.breadcrumb('auth.google.start');
    final account = await _google.signIn();
    if (account == null) {
      throw AuthCancelledException('Google girişi iptal edildi');
    }

    final auth = await account.authentication;
    final accessToken = auth.accessToken;
    final idToken = auth.idToken;

    if (accessToken == null || accessToken.isEmpty) {
      throw AuthException('Google access token alınamadı');
    }

    final user = AuthUser(
      id: account.id,
      provider: AuthProvider.google,
      email: account.email,
      displayName: account.displayName,
      photoUrl: account.photoUrl,
      signedInAt: DateTime.now(),
    );

    await _persist(user, accessToken: accessToken, idToken: idToken);
    AppLog.info('Auth: Google sign-in ok (${user.email})');
    return user;
  }

  // ── GitHub (OAuth + PKCE) ──────────────────────────────────

  Future<AuthUser> signInWithGitHub() async {
    if (!AuthConfig.githubConfigured) {
      throw AuthException(
        'GitHub OAuth yapılandırılmamış. '
        'GITHUB_OAUTH_CLIENT_ID dart-define ile verilmeli.',
      );
    }

    AppLog.breadcrumb('auth.github.start');

    final result = await _appAuth.authorizeAndExchangeCode(
      AuthorizationTokenRequest(
        AuthConfig.githubClientId,
        AuthConfig.githubRedirectUri,
        serviceConfiguration: const AuthorizationServiceConfiguration(
          authorizationEndpoint: 'https://github.com/login/oauth/authorize',
          tokenEndpoint: 'https://github.com/login/oauth/access_token',
        ),
        scopes: const ['read:user', 'user:email'],
        allowInsecureConnections: false,
      ),
    );

    final accessToken = result.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw AuthException('GitHub access token alınamadı');
    }

    final profile = await _fetchGitHubProfile(accessToken);

    final user = AuthUser(
      id: profile['id']?.toString() ?? 'github-unknown',
      provider: AuthProvider.github,
      email: profile['email'] as String?,
      displayName: (profile['name'] as String?) ??
          (profile['login'] as String?),
      photoUrl: profile['avatar_url'] as String?,
      signedInAt: DateTime.now(),
    );

    await _persist(
      user,
      accessToken: accessToken,
      idToken: result.idToken,
      refreshToken: result.refreshToken,
    );
    AppLog.info('Auth: GitHub sign-in ok (${user.label})');
    return user;
  }

  Future<Map<String, dynamic>> _fetchGitHubProfile(String accessToken) async {
    final response = await http.get(
      Uri.parse('https://api.github.com/user'),
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
    );

    if (response.statusCode != 200) {
      throw AuthException(
        'GitHub profil okunamadı (HTTP ${response.statusCode})',
      );
    }

    final map = jsonDecode(response.body) as Map<String, dynamic>;

    // Primary email may be null if not public; try /user/emails.
    if (map['email'] == null) {
      try {
        final emailRes = await http.get(
          Uri.parse('https://api.github.com/user/emails'),
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Accept': 'application/vnd.github+json',
            'X-GitHub-Api-Version': '2022-11-28',
          },
        );
        if (emailRes.statusCode == 200) {
          final list = jsonDecode(emailRes.body) as List<dynamic>;
          for (final item in list) {
            final m = item as Map<String, dynamic>;
            if (m['primary'] == true && m['email'] is String) {
              map['email'] = m['email'];
              break;
            }
          }
        }
      } catch (e) {
        AppLog.warn('Auth: GitHub email fetch skipped', e);
      }
    }

    return map;
  }

  // ── Guest ──────────────────────────────────────────────────

  Future<AuthUser> continueAsGuest() async {
    AppLog.breadcrumb('auth.guest');
    final user = AuthUser(
      id: 'guest',
      provider: AuthProvider.guest,
      displayName: 'Misafir',
      signedInAt: DateTime.now(),
    );
    await _persist(user);
    AppLog.info('Auth: guest session started');
    return user;
  }

  // ── Sign out ───────────────────────────────────────────────

  Future<void> signOut() async {
    AppLog.breadcrumb('auth.signOut');
    try {
      final prefs = await SharedPreferences.getInstance();
      final providerId = prefs.getString(_kProvider);
      if (providerId == AuthProvider.google.id) {
        await _google.signOut();
      }
    } catch (e) {
      AppLog.warn('Auth: provider signOut failed', e);
    }
    await _clearLocal();
    AppLog.info('Auth: signed out');
  }

  // ── Token access (for future API calls) ────────────────────

  Future<String?> readAccessToken() => _secure.read(key: _kAccessToken);
  Future<String?> readIdToken() => _secure.read(key: _kIdToken);

  // ── Persistence helpers ────────────────────────────────────

  Future<void> _persist(
    AuthUser user, {
    String? accessToken,
    String? idToken,
    String? refreshToken,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kProfile, jsonEncode(user.toJson()));
    await prefs.setString(_kProvider, user.provider.id);

    if (accessToken != null && accessToken.isNotEmpty) {
      await _secure.write(key: _kAccessToken, value: accessToken);
    } else {
      await _secure.delete(key: _kAccessToken);
    }
    if (idToken != null && idToken.isNotEmpty) {
      await _secure.write(key: _kIdToken, value: idToken);
    } else {
      await _secure.delete(key: _kIdToken);
    }
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _secure.write(key: _kRefreshToken, value: refreshToken);
    } else {
      await _secure.delete(key: _kRefreshToken);
    }
  }

  Future<void> _clearLocal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kProfile);
    await prefs.remove(_kProvider);
    await _secure.delete(key: _kAccessToken);
    await _secure.delete(key: _kIdToken);
    await _secure.delete(key: _kRefreshToken);
  }
}

// ── Errors ─────────────────────────────────────────────────

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

class AuthCancelledException extends AuthException {
  AuthCancelledException(super.message);
}
