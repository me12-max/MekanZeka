# Sürüm yayınlama

Bir `v*` etiketi, `🚀 Build Android APK` iş akışını çalıştırır; son iş (`🚢 GitHub Release`) imzalı APK'ları doğrulayıp GitHub
Release'e koyar. Tire içeren etiketler (`-alpha.1`, `-beta.1`, `-rc.1`) otomatik **pre-release** işaretlenir.

## Adımlar

1. `flutter_app/pubspec.yaml` içindeki `version:` değerini güncelleyin (`x.y.z+n`).
2. `CHANGELOG.md` dosyasını güncelleyin.
3. Değişiklikleri `main`'e gönderin, CI'ın yeşil olduğunu görün.
4. Etiketi atın. Etiketin çekirdeği (`x.y.z`) pubspec sürümüyle **aynı** olmalı, aksi halde iş akışı durur:

   ```bash
   git tag v0.1.0-alpha.1
   git push origin v0.1.0-alpha.1
   ```

5. Actions'ta etiket çalışmasını izleyin. Bitince Release sayfasında iki APK (`arm64-v8a`, `armeabi-v7a`) ve `SHA256SUMS` olur.

## Gerekenler

- Depo secret'ları: `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD`, `KEY_ALIAS`. Etiket çalışmasında bunlardan biri
  eksikse iş akışı hata verir; **debug imzalı APK yayınlanmaz**.
- İş akışı imza sertifikasını `apksigner` ile doğrular ve parmak izini (SHA-256) Release notuna yazar.

## Hata olursa

Release oluşmadıysa sorunu düzeltip etiketi yeniden oluşturun:

```bash
git tag -d v0.1.0-alpha.1
git push origin :refs/tags/v0.1.0-alpha.1
git tag v0.1.0-alpha.1 && git push origin v0.1.0-alpha.1
```

Release zaten oluşmuşsa aynı etiketle yeniden çalıştırma dosyaları günceller (`--clobber`).
