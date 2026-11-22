# Auth / SSO

Mobil öncelikli, sunucusuz kimlik. Desteklenen yöntemler:

| Yöntem | Paket | Not |
|--------|-------|-----|
| Google | `google_sign_in` | Android/iOS native |
| GitHub | `flutter_appauth` (OAuth 2.0 + PKCE) | Client ID gerekli |
| Misafir | yerel | Token yok, kimlik kaydedilmez |

## Akış

1. Uygulama açılır → `AuthController` secure storage’dan oturumu restore eder.
2. Oturum yoksa `LoginScreen` gösterilir.
3. Google / GitHub / Misafir seçilir.
4. Profil → `SharedPreferences`; access/id/refresh token → `flutter_secure_storage`.
5. `AuthStatus.authenticated` → `MekanWorkbench`.

Çıkış: Ayarlar → Hesap → **Çıkış yap**, veya
`ref.read(authControllerProvider.notifier).signOut()`.

## UI entegrasyonu

- **Login gate:** `lib/main.dart` → `_AuthGate`
- **Ayarlar → Hesap kartı:** avatar, sağlayıcı, çıkış onayı
- **Activity bar:** oturum açıksa avatar chip (Ayarlar’a gider)

## Yapılandırma

### Google

Google girişi varsayılan olarak **kapalıdır** (düğme “Google (yapılandırılmadı)” gösterir). Google Cloud
OAuth client'ı hazır olunca derlemeye `--dart-define=GOOGLE_SIGNIN_ENABLED=true` ekleyin.

1. [Google Cloud Console](https://console.cloud.google.com/) → OAuth client (Android + iOS).
2. Android: paket adı + SHA-1 fingerprint ekle.
3. İsteğe bağlı idToken doğrulama için Web client ID:

```bash
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=xxx.apps.googleusercontent.com
```

### GitHub

1. GitHub → Settings → Developer settings → OAuth Apps → New OAuth App.
2. **Authorization callback URL:** `com.mekanzeka.app://oauth/callback`
3. Client ID’yi al (secret gerekmez; public client + PKCE).

```bash
flutter run \
  --dart-define=GITHUB_OAUTH_CLIENT_ID=Iv1.xxxxxxxxxxxx \
  --dart-define=GITHUB_OAUTH_REDIRECT_URI=com.mekanzeka.app://oauth/callback
```

Android `AndroidManifest.xml` içinde redirect activity tanımlı.

### iOS (iskelet eklendiğinde)

`ios/Runner/Info.plist` içine:

```xml
<key>CFBundleURLTypes</key>
<array>
  <dict>
    <key>CFBundleURLSchemes</key>
    <array>
      <string>com.mekanzeka.app</string>
    </array>
  </dict>
</array>
```

Şablon: `ios/Runner/Info.plist.auth-snippet.xml` (bu pakette).

## Kod konumu

```
lib/features/auth/
  domain/auth_user.dart
  domain/auth_state.dart
  data/auth_service.dart
  presentation/auth_providers.dart
  presentation/login_screen.dart
```

## Sonraki (opsiyonel)

- Sunucu geldiğinde JWT / session backend doğrulaması
- RBAC (Roadmap Faz 3)
- l10n anahtarları (şimdilik TR sabit metinler hesap kartında)
