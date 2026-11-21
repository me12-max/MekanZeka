// ============================================================
// MekanZeka — Auth Riverpod providers
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_service.dart';
import '../domain/auth_state.dart';
import '../domain/auth_user.dart';

final authServiceProvider = Provider<AuthService>((ref) => AuthService());

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  AuthService get _service => ref.read(authServiceProvider);

  @override
  AuthState build() {
    // Kick off restore once; UI watches [state].
    Future.microtask(_restore);
    return AuthState.unknown;
  }

  Future<void> _restore() async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final user = await _service.restoreSession();
      if (user != null) {
        state = AuthState(
          status: AuthStatus.authenticated,
          user: user,
        );
      } else {
        state = AuthState.unauthenticated;
      }
    } catch (e) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> signInWithGoogle() => _run(() => _service.signInWithGoogle());

  Future<void> signInWithGitHub() => _run(() => _service.signInWithGitHub());

  Future<void> continueAsGuest() => _run(() => _service.continueAsGuest());

  Future<void> signOut() async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _service.signOut();
      state = AuthState.unauthenticated;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> _run(Future<AuthUser> Function() action) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final user = await action();
      state = AuthState(
        status: AuthStatus.authenticated,
        user: user,
      );
    } on AuthCancelledException {
      // User dismissed the provider UI — stay unauthenticated, no error toast.
      state = state.copyWith(isBusy: false, clearError: true);
    } catch (e) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: e.toString(),
      );
    }
  }
}
