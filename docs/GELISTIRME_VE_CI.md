# Geliştirme ve CI

**Doğrulama durumu (2026-11-02):** Komutlar `.github/workflows/*.yml`, `Cargo.toml` ve `scripts/` dosyalarından
derlendi; bu belge için komutlar çalıştırılmadı. Termux'ta doğrulanan son durum: `IS_LISTESI.md` başlığı.

## 1. Yerel doğrulama (Termux / Linux)

```bash
cargo fmt --all -- --check
cargo clippy --all-targets -- -D warnings
cargo test --all-targets                      # varsayılan backend-wasmtime
cargo test -p mekanzeka-terminal               # kök test bu crate'i koşmaz
cargo test -p mekanzeka-intent
cargo test --no-default-features --features backend-wasmi   # Android'e giden backend
cargo test --lib terminal                     # host terminal entegrasyonu
```

Flutter (`flutter_app/`): `flutter pub get && flutter analyze lib && flutter test`
(`tool/check_file_sizes.sh` god-file sınırını denetler; `test/architecture_test.dart` katman kurallarını).

Sunucu uçtan uca betiği: `scripts/verify_all.sh` (çalışan bir sunucu ve `MEKANZEKA_API_KEYS` / `MEKANZEKA_ADMIN_KEY` gerekir).

## 2. Test katmanları

| Katman | Nerede |
|---|---|
| Birim | modül içi `#[cfg(test)]` |
| Güvenlik değişmezleri / rastgele | `src/tests/security_invariants_tests.rs` |
| Sahte HTTP (GitHub) | `src/github/mock_tests.rs`, `github_flow_tests.rs` |
| Terminal crate | `mekanzeka-terminal/tests` (+ `version_sync.rs`) |
| Araç zinciri tutarlılığı | `src/tests/toolchain_sync_tests.rs` (MSRV, CI sürümü) |
| Flutter | `flutter_app/test`, `integration_test` |

## 3. CI işleri

`ci.yml` (Rust): `fmt`, `clippy`, `test`, `terminal-matrix` (linux zorunlu; macOS/Windows deneysel),
`terminal-store-mode`, `test-wasmi`, `msrv` (şimdilik `continue-on-error`), `audit`, `deny` ve `unused-deps` (bilgilendirici).
`build_apk.yml`: FRB codegen doğrulaması → `flutter analyze` + test (kapsama tabanı %8) → Rust `.so` (cargo-ndk, ABI matrisi) → APK.
`frb_codegen.yml` köprü dosyalarını üretir; `bench.yml` benchmark çalıştırır.

## 4. Araç zinciri

- Rust sürümü CI'da sabit (`RUST_VERSION`); MSRV `Cargo.toml` `rust-version` ile aynı olmalı (test denetler).
- Android derlemesi `backend-wasmi` ile yapılır (JIT Play Store'da yasak); masaüstü varsayılanı `backend-wasmtime`.

## 5. Sürüm ritüeli (mekanzeka-terminal)

1. `mekanzeka-terminal/Cargo.toml` sürümünü artır.
2. `CHANGELOG.md`'ye **en üste** girdi ekle (sıra: yeni → eski).
3. README başlığı ve `lib.rs` üst yorumu aynı sürümü göstermeli (`tests/version_sync.rs` denetler).
4. `docs/TERMINAL_RELEASE.md` güncellenir.
5. `cargo test -p mekanzeka-terminal && cargo clippy --all-targets -- -D warnings`.

## 6. Ağ kısıtı notu

Bazı sandbox ortamlarında crates.io'ya erişim yoktur; orada `cargo` derleme/test çalışmaz. Doğrulamayı Termux veya Actions'ta yapın.
