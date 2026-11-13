# Flutter 3.47 Migration Notes

Proje, [Flutter release notes](https://docs.flutter.dev/release/release-notes) üzerindeki **en güncel stabil sürüm** olan **Flutter 3.47.8** (Dart 3.13.7, 2026-10-23) hedefine göre refactor edildi.

## Yapılan değişiklikler

### 1. `pubspec.yaml`
- `environment.sdk`: `^3.13.0`
- `environment.flutter`: `>=3.47.0 <3.48.0`
- Bağımlılıklar güncellendi (riverpod, path_provider, file_picker, shared_preferences, secure_storage, http, archive, flutter_lints 5, ffigen 18, build_runner).
- `archive` 4.x major’a çıkarıldı (API uyumlu kullanım varsayıldı).

### 2. Android Gradle (AGP 9.1 + Java 17)
- `settings.gradle`: AGP **9.1.0**, Kotlin Gradle Plugin **2.4.0**
- `gradle-wrapper.properties`: Gradle **9.3.1**
- `app/build.gradle`:
  - `compileSdk` / `targetSdk` / `minSdk` / `ndkVersion` → Flutter SDK değişkenleri
  - Java / Kotlin JVM target → **17**
- `gradle.properties`: AGP 9 notları eklendi

### 3. CI
- `.github/workflows/build_apk.yml`: `FLUTTER_VERSION: '3.47.8'`

### 4. Analyzer
- `analysis_options.yaml` flutter_lints 5 ile uyumlu bırakıldı.

## Kırılma riski / dikkat edilmesi gerekenler

| Alan | Durum | Aksiyon |
|------|--------|---------|
| `Color.withOpacity` | Hâlâ çalışıyor, deprece | İleride `withValues(alpha:)` |
| `describeEnum` | 3.47’de kaldırıldı | Kodda kullanılmıyor |
| Material 3 | Zaten `useMaterial3: true` | Değişiklik yok |
| Built-in Kotlin (`android.builtInKotlin=true`) | Henüz açılmadı | Plugin uyumu tamamlanınca |
| `flutter_rust_bridge` 2.12 | SDK 3.13 ile uyumlu tutuldu | Gerekirse codegen yeniden çalıştırın |
| `archive` 4.x | Major | Kullanım noktalarını test edin |

## Yerel doğrulama

```bash
cd flutter_app
flutter --version   # 3.47.x olmalı
flutter pub get
flutter analyze
flutter test
# Android:
flutter build apk --debug
```

## Kaynaklar
- https://docs.flutter.dev/release/release-notes
- https://docs.flutter.dev/release/release-notes/release-notes-3.47.0
- https://docs.flutter.dev/release/breaking-changes#released-in-flutter-3-47
- Flutter 3.47 verified Android matrix: AGP 9.1.0, Gradle 9.3.1, KGP 2.4.0, Java 17
