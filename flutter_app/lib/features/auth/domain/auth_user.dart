// ============================================================
// MekanZeka — Auth user model
//
// Client-side identity only (no server yet).
// Provider tokens live in flutter_secure_storage; this model
// holds the non-secret profile surface shown in the UI.
// ============================================================

/// Supported sign-in methods.
enum AuthProvider {
  google,
  github,
  guest,
}

extension AuthProviderX on AuthProvider {
  String get id {
    switch (this) {
      case AuthProvider.google:
        return 'google';
      case AuthProvider.github:
        return 'github';
      case AuthProvider.guest:
        return 'guest';
    }
  }

  String get displayName {
    switch (this) {
      case AuthProvider.google:
        return 'Google';
      case AuthProvider.github:
        return 'GitHub';
      case AuthProvider.guest:
        return 'Misafir';
    }
  }

  static AuthProvider? fromId(String? raw) {
    switch (raw) {
      case 'google':
        return AuthProvider.google;
      case 'github':
        return AuthProvider.github;
      case 'guest':
        return AuthProvider.guest;
      default:
        return null;
    }
  }
}

/// Lightweight user identity kept in memory after sign-in.
class AuthUser {
  final String id;
  final AuthProvider provider;
  final String? email;
  final String? displayName;
  final String? photoUrl;
  final DateTime signedInAt;

  const AuthUser({
    required this.id,
    required this.provider,
    this.email,
    this.displayName,
    this.photoUrl,
    required this.signedInAt,
  });

  bool get isGuest => provider == AuthProvider.guest;

  String get label {
    if (displayName != null && displayName!.trim().isNotEmpty) {
      return displayName!.trim();
    }
    if (email != null && email!.trim().isNotEmpty) {
      return email!.trim();
    }
    if (isGuest) return 'Misafir';
    return provider.displayName;
  }

  AuthUser copyWith({
    String? id,
    AuthProvider? provider,
    String? email,
    String? displayName,
    String? photoUrl,
    DateTime? signedInAt,
  }) {
    return AuthUser(
      id: id ?? this.id,
      provider: provider ?? this.provider,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      photoUrl: photoUrl ?? this.photoUrl,
      signedInAt: signedInAt ?? this.signedInAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'provider': provider.id,
        'email': email,
        'displayName': displayName,
        'photoUrl': photoUrl,
        'signedInAt': signedInAt.toIso8601String(),
      };

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String? ?? 'unknown',
      provider: AuthProviderX.fromId(json['provider'] as String?) ??
          AuthProvider.guest,
      email: json['email'] as String?,
      displayName: json['displayName'] as String?,
      photoUrl: json['photoUrl'] as String?,
      signedInAt: DateTime.tryParse(json['signedInAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  @override
  String toString() =>
      'AuthUser(id: $id, provider: ${provider.id}, label: $label)';
}
