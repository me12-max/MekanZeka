# Contributing / Katkıda bulunma

[English](#english) | [Türkçe](#türkçe)

## English

Thanks for your interest in MekanZeka! The project is in **alpha**, so for anything larger than a small fix please open an
issue first so we can agree on the approach.

> **Security problems:** do not open a public issue. See [`SECURITY.md`](SECURITY.md).

### Ways to help

- Report bugs and suggest features (use the issue forms).
- **Move hard-coded Turkish UI text into the ARB files.** About 500 strings in the app are still Turkish only; this is the best
  first contribution. See [`flutter_app/docs/I18N.md`](flutter_app/docs/I18N.md) for the list of remaining files.
- Add tests for screens that have little coverage (the CI summary lists the largest gaps).
- Improve documentation. Many files under `docs/` are Turkish and could use English versions.

### Development setup

Rust 1.88 or newer and Flutter 3.47.8 (the versions CI uses). More detail: [`docs/GELISTIRME_VE_CI.md`](docs/GELISTIRME_VE_CI.md).

```bash
# Rust
cargo fmt --all -- --check
cargo clippy --all-targets -- -D warnings
cargo test --all-targets                                   # backend-wasmtime
cargo test --no-default-features --features backend-wasmi  # the backend shipped on Android

# Flutter
cd flutter_app
flutter pub get
flutter analyze lib
flutter test
python3 tool/l10n_gen.py --check      # ARB files and generated Dart must match
bash tool/check_file_sizes.sh         # keep files under the size limits (450 lines for views/features)
```

### Pull requests

1. Fork the repository and create a branch from `main`.
2. Keep the change focused. Add or update tests for behaviour changes.
3. If you edit `app_en.arb` or `app_tr.arb`, change **both** files and run `python3 tool/l10n_gen.py` (do not edit the generated
   `app_localizations*.dart` files by hand).
4. Do not hand-edit generated bridge files under `flutter_app/lib/src/rust/`; see the development guide for how to regenerate them.
5. Update `CHANGELOG.md` for user-visible changes.
6. Use a short, descriptive commit message, for example `fix(terminal): ask before running rm` or `docs: add English architecture overview`.
7. Open the pull request and fill in the template. CI must be green.

### License

By submitting a contribution you agree that it is licensed under the [Apache License 2.0](LICENSE) (section 5 of the license).

## Türkçe

MekanZeka'ya ilginiz için teşekkürler! Proje **alfa** aşamasında; küçük bir düzeltmeden büyük her değişiklik için önce bir issue
açıp yaklaşımı birlikte netleştirelim.

> **Güvenlik sorunları:** herkese açık issue açmayın. Bkz. [`SECURITY.md`](SECURITY.md).

### Nasıl yardım edebilirsiniz

- Hata bildirin, özellik önerin (issue formlarını kullanın).
- **Koda gömülü Türkçe arayüz metinlerini ARB dosyalarına taşıyın.** Uygulamada yaklaşık 500 metin hâlâ yalnızca Türkçe; en iyi ilk
  katkı budur. Kalan dosyaların listesi: [`flutter_app/docs/I18N.md`](flutter_app/docs/I18N.md).
- Kapsamı düşük ekranlar için test ekleyin (CI özeti en büyük boşlukları listeler).
- Dokümantasyonu iyileştirin. `docs/` altındaki birçok dosya Türkçe; İngilizce karşılıkları işe yarar.

### Geliştirme ortamı

Rust 1.88 veya üzeri ve Flutter 3.47.8 (CI'ın kullandığı sürümler). Ayrıntı: [`docs/GELISTIRME_VE_CI.md`](docs/GELISTIRME_VE_CI.md).
Komutlar için yukarıdaki İngilizce bölümdeki bloğu kullanın.

### Pull request'ler

1. Depoyu çatallayın (fork) ve `main`'den bir dal oluşturun.
2. Değişikliği odaklı tutun. Davranış değişikliklerinde test ekleyin veya güncelleyin.
3. `app_en.arb` veya `app_tr.arb` dosyasını değiştirirseniz **her ikisini** değiştirin ve `python3 tool/l10n_gen.py` çalıştırın
   (üretilmiş `app_localizations*.dart` dosyalarını elle düzenlemeyin).
4. `flutter_app/lib/src/rust/` altındaki üretilmiş köprü dosyalarını elle düzenlemeyin; yeniden üretme için geliştirme kılavuzuna bakın.
5. Kullanıcıya görünen değişiklikler için `CHANGELOG.md` dosyasını güncelleyin.
6. Kısa ve açıklayıcı bir commit mesajı yazın, örn. `fix(terminal): rm çalıştırmadan önce sor` veya `docs: İngilizce mimari özeti`.
7. Pull request'i açıp şablonu doldurun. CI yeşil olmalıdır.

### Lisans

Katkı göndererek, katkınızın [Apache Lisansı 2.0](LICENSE) ile lisanslanmasını (lisansın 5. maddesi) kabul etmiş olursunuz.
