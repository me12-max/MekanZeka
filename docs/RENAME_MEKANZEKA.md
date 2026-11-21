# AetherOS → MekanZeka: geçiş notları

Ad çakışması nedeniyle proje adı **MekanZeka** oldu. Kırıcı değişiklikler:

| Alan | Eski | Yeni |
|---|---|---|
| Ortam değişkenleri | `AETHEROS_*` | `MEKANZEKA_*` (ör. `AETHEROS_API_KEYS` → `MEKANZEKA_API_KEYS`) |
| Rust crate / ikili | `aetheros`, `aetheros-terminal`, `aetheros-intent`, `aetheros-workspace` | `mekanzeka`, `mekanzeka-terminal`, `mekanzeka-intent`, `mekanzeka-workspace` |
| Android paket kimliği | `com.aetheros.app` | `com.mekanzeka.app` — **yeni uygulama** sayılır, eski kurulum güncellenmez |
| GitHub OAuth callback | `com.aetheros.app://oauth/callback` | `com.mekanzeka.app://oauth/callback` — OAuth App ayarında güncelle |
| Dart paketi | `aetheros_app` | `mekanzeka_app` |
| Yerel kütüphane | `libaetheros.so` | `libmekanzeka.so` |
| WASM host içe aktarımları | `aetheros_log`, `aetheros_now_ms` | `mekanzeka_log`, `mekanzeka_now_ms` (eski WASM modülleri yeniden derlenmeli) |
| Python SDK | `aetheros` / `aetheros-sdk` | `mekanzeka` / `mekanzeka-sdk` |
| Veritabanı dosyası | `aetheros.db` | `mekanzeka.db` (varsayılan yol; `MEKANZEKA_DB_PATH` ile değişir) |
| Yedek | `.aetheros`, `aetheros_backup_version` | `.mekanzeka`, `mekanzeka_backup_version` — eski yedekler içe aktarılamaz |
| Uygulama içi kayıt anahtarı | `aetheros_wasm_modules` | `mekanzeka_wasm_modules` — kayıtlı modüller sıfırlanır |
| Arayüz sınıfları | `Aether*` | `Mekan*` |

Elle yapılacaklar: kendi ortamındaki (Termux profili, `.env`, docker-compose, CI)
`AETHEROS_*` değişkenlerini yeniden adlandır; eski `aetheros.db` verisi gerekiyorsa
dosyayı `mekanzeka.db` olarak taşı. GitHub Actions sır adları (`KEYSTORE_*`, `KEY_*`)
marka içermediği için değişmedi.
