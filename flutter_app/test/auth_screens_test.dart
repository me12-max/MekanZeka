// LoginScreen + AccountSection widget testleri.
//
// Gerçek AuthService (google_sign_in / flutter_appauth / secure storage)
// kullanılmaz: authServiceProvider sahte bir servisle override edilir.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mekanzeka_app/features/auth/data/auth_service.dart';
import 'package:mekanzeka_app/features/auth/domain/auth_state.dart';
import 'package:mekanzeka_app/features/auth/domain/auth_user.dart';
import 'package:mekanzeka_app/features/auth/presentation/auth_providers.dart';
import 'package:mekanzeka_app/features/auth/presentation/login_screen.dart';
import 'package:mekanzeka_app/features/settings/presentation/account_section.dart';
import 'package:mekanzeka_app/l10n/app_localizations.dart';

AuthUser _user(
  AuthProvider provider, {
  String? displayName,
  String? email,
}) =>
    AuthUser(
      id: '${provider.id}-1',
      provider: provider,
      displayName: displayName,
      email: email,
      signedInAt: DateTime(2026, 11, 21),
    );

class _FakeAuthService implements AuthService {
  AuthUser? restored;
  Object? restoreError;
  Object? signOutError;
  Future<AuthUser> Function()? onGoogle;
  Future<AuthUser> Function()? onGitHub;

  int googleCalls = 0;
  int githubCalls = 0;
  int guestCalls = 0;
  int signOutCalls = 0;

  @override
  Future<AuthUser?> restoreSession() async {
    if (restoreError != null) throw restoreError!;
    return restored;
  }

  @override
  Future<AuthUser> signInWithGoogle() {
    googleCalls++;
    return (onGoogle ?? () async => _user(AuthProvider.google))();
  }

  @override
  Future<AuthUser> signInWithGitHub() {
    githubCalls++;
    return (onGitHub ?? () async => _user(AuthProvider.github))();
  }

  @override
  Future<AuthUser> continueAsGuest() async {
    guestCalls++;
    return _user(AuthProvider.guest, displayName: 'Misafir');
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (signOutError != null) throw signOutError!;
  }

  @override
  Future<String?> readAccessToken() async => null;

  @override
  Future<String?> readIdToken() async => null;
}

/// Pencereyi büyütür (kaydırmadan tüm düğmeler görünsün), ekranı kurar ve
/// geri yükleme mikro görevinin bitmesi için birkaç kare ilerletir.
/// `pumpAndSettle` KULLANILMAZ: meşgulken dönen gösterge hiç yerleşmez.
Future<ProviderContainer> _pumpScreen(
  WidgetTester tester,
  Widget screen,
  _FakeAuthService fake, {
  Locale locale = const Locale('tr'),
}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [authServiceProvider.overrideWithValue(fake)],
      child: MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: screen,
      ),
    ),
  );
  await _flush(tester);
  return ProviderScope.containerOf(
    tester.element(find.byType(MaterialApp)),
    listen: false,
  );
}

Future<void> _flush(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

String get _googleLabel =>
    AuthConfig.googleConfigured ? 'Google ile devam et' : 'Google (yapılandırılmadı)';

FilledButton _filled(WidgetTester tester, String label) => tester.widget<FilledButton>(
      find
          .ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is FilledButton),
          )
          .first,
    );

OutlinedButton _guestButton(WidgetTester tester) => tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Misafir olarak devam et'),
    );

void main() {
  group('LoginScreen', () {
    testWidgets('başlık, sağlayıcı düğmeleri ve misafir girişi görünür',
        (tester) async {
      await _pumpScreen(tester, const LoginScreen(), _FakeAuthService());

      expect(find.text('MekanZeka'), findsOneWidget);
      expect(find.text(_googleLabel), findsOneWidget);
      expect(find.text('veya'), findsOneWidget);
      expect(find.text('Misafir olarak devam et'), findsOneWidget);
      expect(
        find.text(AuthConfig.githubConfigured
            ? 'GitHub ile devam et'
            : 'GitHub (yapılandırılmadı)'),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        _filled(tester, _googleLabel).onPressed,
        AuthConfig.googleConfigured ? isNotNull : isNull,
      );
      expect(_guestButton(tester).onPressed, isNotNull);
    });

    testWidgets('İngilizce dilinde metinler İngilizce görünür', (tester) async {
      await _pumpScreen(
        tester,
        const LoginScreen(),
        _FakeAuthService(),
        locale: const Locale('en'),
      );

      expect(find.text('Auditable AI coding agent'), findsOneWidget);
      expect(find.text('Sign in to continue'), findsOneWidget);
      expect(
        find.text(AuthConfig.googleConfigured
            ? 'Continue with Google'
            : 'Google (not configured)'),
        findsOneWidget,
      );
      expect(find.text('or'), findsOneWidget);
      expect(find.text('Continue as guest'), findsOneWidget);
      expect(find.text('Misafir olarak devam et'), findsNothing);
    });

    testWidgets('GitHub yapılandırılmamışsa düğmesi devre dışıdır',
        (tester) async {
      // --dart-define=GITHUB_OAUTH_CLIENT_ID ile derlenmişse bu senaryo geçersiz.
      if (AuthConfig.githubConfigured) return;
      final fake = _FakeAuthService();
      await _pumpScreen(tester, const LoginScreen(), fake);

      expect(_filled(tester, 'GitHub (yapılandırılmadı)').onPressed, isNull);
      expect(fake.githubCalls, 0);
    });

    testWidgets('misafir olarak devam et oturum açar', (tester) async {
      final fake = _FakeAuthService();
      final container = await _pumpScreen(tester, const LoginScreen(), fake);
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);

      await tester.tap(find.text('Misafir olarak devam et'));
      await _flush(tester);

      expect(fake.guestCalls, 1);
      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.isGuest, isTrue);
      expect(state.isBusy, isFalse);
    });

    // Google düğmesi yalnızca --dart-define=GOOGLE_SIGNIN_ENABLED=true ile açılır.
    // Denetleyici akışları bu yüzden düğmeye değil doğrudan notifier'a verilerek sınanır.
    testWidgets('Google yapılandırılmamışsa düğmesi devre dışıdır',
        (tester) async {
      if (AuthConfig.googleConfigured) return;
      final fake = _FakeAuthService();
      await _pumpScreen(tester, const LoginScreen(), fake);

      expect(_filled(tester, 'Google (yapılandırılmadı)').onPressed, isNull);
      expect(fake.googleCalls, 0);
    });

    testWidgets('Google girişi başarılı olunca oturum açılır', (tester) async {
      final fake = _FakeAuthService();
      final container = await _pumpScreen(tester, const LoginScreen(), fake);

      await container.read(authControllerProvider.notifier).signInWithGoogle();
      await _flush(tester);

      expect(fake.googleCalls, 1);
      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.user?.provider, AuthProvider.google);
    });

    testWidgets('Google hatası ekranda gösterilir ve girişler yeniden açılır',
        (tester) async {
      final fake = _FakeAuthService()
        ..onGoogle = () async => throw AuthException('Google access token alınamadı');
      final container = await _pumpScreen(tester, const LoginScreen(), fake);

      await container.read(authControllerProvider.notifier).signInWithGoogle();
      await _flush(tester);

      expect(find.text('Google access token alınamadı'), findsOneWidget);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.isBusy, isFalse);
      expect(_guestButton(tester).onPressed, isNotNull);
    });

    testWidgets('kullanıcı girişi iptal ederse hata gösterilmez',
        (tester) async {
      final fake = _FakeAuthService()
        ..onGoogle =
            () async => throw AuthCancelledException('Google girişi iptal edildi');
      final container = await _pumpScreen(tester, const LoginScreen(), fake);

      await container.read(authControllerProvider.notifier).signInWithGoogle();
      await _flush(tester);

      expect(find.text('Google girişi iptal edildi'), findsNothing);
      final state = container.read(authControllerProvider);
      expect(state.status, AuthStatus.unauthenticated);
      expect(state.errorMessage, isNull);
      expect(state.isBusy, isFalse);
    });

    testWidgets('giriş sürerken gösterge çıkar ve düğmeler kilitlenir',
        (tester) async {
      final completer = Completer<AuthUser>();
      final fake = _FakeAuthService()..onGoogle = () => completer.future;
      final container = await _pumpScreen(tester, const LoginScreen(), fake);

      final pending =
          container.read(authControllerProvider.notifier).signInWithGoogle();
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(_filled(tester, _googleLabel).onPressed, isNull);
      expect(_guestButton(tester).onPressed, isNull);

      completer.complete(_user(AuthProvider.google, email: 'a@b.c'));
      await pending;
      await _flush(tester);

      expect(find.byType(CircularProgressIndicator), findsNothing);
      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.user?.email, 'a@b.c');
    });

    testWidgets('oturum geri yüklenemezse hata mesajı gösterilir',
        (tester) async {
      final fake = _FakeAuthService()..restoreError = Exception('disk dolu');
      await _pumpScreen(tester, const LoginScreen(), fake);

      expect(find.textContaining('disk dolu'), findsOneWidget);
    });

    testWidgets('kayıtlı oturum varsa durum authenticated olur',
        (tester) async {
      final fake = _FakeAuthService()
        ..restored = _user(AuthProvider.github, displayName: 'Ayşe');
      final container = await _pumpScreen(tester, const LoginScreen(), fake);

      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.user?.label, 'Ayşe');
    });
  });

  group('AccountSection', () {
    Widget host() => const Scaffold(body: AccountSection());

    testWidgets('oturum yokken boş durum ve çıkış düğmesi yok', (tester) async {
      await _pumpScreen(tester, host(), _FakeAuthService());

      expect(find.text('HESAP'), findsOneWidget);
      expect(find.text('Oturum yok'), findsOneWidget);
      expect(find.text('Giriş yapılmadı'), findsOneWidget);
      expect(find.text('?'), findsOneWidget);
      expect(find.text('Çıkış yap'), findsNothing);
    });

    testWidgets('İngilizce: misafir adı, alt metin ve çıkış metni yerelleşir',
        (tester) async {
      // Depoda 'Misafir' yazsa bile ekranda seçili dilde gösterilir.
      final fake = _FakeAuthService()
        ..restored = _user(AuthProvider.guest, displayName: 'Misafir');
      await _pumpScreen(tester, host(), fake, locale: const Locale('en'));

      expect(find.text('ACCOUNT'), findsOneWidget);
      expect(find.text('Guest'), findsOneWidget);
      expect(find.text('G'), findsOneWidget);
      expect(find.text('Guest mode — identity is not saved'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(find.text('Misafir'), findsNothing);
    });

    testWidgets('misafir kullanıcı: etiket, alt metin, avatar harfi',
        (tester) async {
      final fake = _FakeAuthService()
        ..restored = _user(AuthProvider.guest, displayName: 'Misafir');
      await _pumpScreen(tester, host(), fake);

      expect(find.text('Misafir'), findsOneWidget);
      expect(find.text('Misafir modu — kimlik kaydedilmez'), findsOneWidget);
      expect(find.text('M'), findsOneWidget);
      expect(find.text('Çıkış yap'), findsOneWidget);
    });

    testWidgets('Google kullanıcısı: ad, e-posta ve avatar harfi görünür',
        (tester) async {
      final fake = _FakeAuthService()
        ..restored = _user(
          AuthProvider.google,
          displayName: 'Ayşe Kaya',
          email: 'ayse@example.com',
        );
      await _pumpScreen(tester, host(), fake);

      expect(find.text('Ayşe Kaya'), findsOneWidget);
      expect(find.text('ayse@example.com'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('GitHub kullanıcısı e-postasızsa sağlayıcı adına düşer',
        (tester) async {
      final fake = _FakeAuthService()..restored = _user(AuthProvider.github);
      await _pumpScreen(tester, host(), fake);

      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('GitHub hesabı'), findsOneWidget);
      expect(find.text('G'), findsOneWidget);
    });

    testWidgets('çıkışta vazgeçilirse oturum korunur, onaylanırsa kapanır',
        (tester) async {
      final fake = _FakeAuthService()
        ..restored = _user(AuthProvider.google, displayName: 'Ayşe Kaya');
      final container = await _pumpScreen(tester, host(), fake);

      await tester.tap(find.text('Çıkış yap'));
      await tester.pumpAndSettle();
      expect(
        find.text('Oturum kapatılacak. Yerel çalışma alanı silinmez.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(fake.signOutCalls, 0);
      expect(container.read(authControllerProvider).isAuthenticated, isTrue);

      await tester.tap(find.text('Çıkış yap'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Çıkış yap'));
      await tester.pumpAndSettle();

      expect(fake.signOutCalls, 1);
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
      expect(find.text('Oturum yok'), findsOneWidget);
    });

    testWidgets('çıkış hatasında oturum korunur ve hata durumda tutulur',
        (tester) async {
      final fake = _FakeAuthService()
        ..restored = _user(AuthProvider.google, displayName: 'Ayşe Kaya')
        ..signOutError = Exception('ağ yok');
      final container = await _pumpScreen(tester, host(), fake);

      await tester.tap(find.text('Çıkış yap'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Çıkış yap'));
      await tester.pumpAndSettle();

      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.isBusy, isFalse);
      expect(state.errorMessage, contains('ağ yok'));
      expect(find.text('Çıkış yap'), findsOneWidget);
    });
  });
}
