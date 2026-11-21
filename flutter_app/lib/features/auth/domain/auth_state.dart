// ============================================================
// MekanZeka — Auth session state
// ============================================================

import 'auth_user.dart';

/// High-level auth status for the app gate.
enum AuthStatus {
  /// Still reading secure storage / SharedPreferences.
  unknown,

  /// No session — show login screen.
  unauthenticated,

  /// Signed in (Google / GitHub / Guest).
  authenticated,
}

class AuthState {
  final AuthStatus status;
  final AuthUser? user;
  final String? errorMessage;
  final bool isBusy;

  const AuthState({
    required this.status,
    this.user,
    this.errorMessage,
    this.isBusy = false,
  });

  static const unknown = AuthState(status: AuthStatus.unknown);
  static const unauthenticated = AuthState(status: AuthStatus.unauthenticated);

  bool get isAuthenticated =>
      status == AuthStatus.authenticated && user != null;

  bool get isGuest => user?.isGuest == true;

  AuthState copyWith({
    AuthStatus? status,
    AuthUser? user,
    String? errorMessage,
    bool? isBusy,
    bool clearUser = false,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isBusy: isBusy ?? this.isBusy,
    );
  }

  @override
  String toString() =>
      'AuthState(status: $status, user: $user, busy: $isBusy, error: $errorMessage)';
}
