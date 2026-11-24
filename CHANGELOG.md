# Değişiklik günlüğü

Biçim: [Keep a Changelog](https://keepachangelog.com/tr/1.1.0/). Sürüm numaraları `Cargo.toml` ile aynıdır.
`mekanzeka-terminal` kendi günlüğünü tutar: [`mekanzeka-terminal/CHANGELOG.md`](mekanzeka-terminal/CHANGELOG.md).
Doğrulama notu: "doğrulandı" yalnız komutun çıktısı görülmüşse yazılır.

## [Yayımlanmamış] — Rust dondurma adayı

### Eklendi
- Topluluk dosyaları: `SECURITY.md` (özel zafiyet bildirimi), `CONTRIBUTING.md`, issue formları (hata/özellik), PR şablonu ve Dependabot (cargo, pub, github-actions, docker).
- Release: `v*` etiketi imzalı APK'ları (arm64-v8a, armeabi-v7a) derleyip `SHA256SUMS` ile GitHub Release'e koyar (alfa/beta/rc → pre-release). Debug imzalı yayın engellenir; etiket ↔ pubspec sürümü kontrol edilir. Bkz. `docs/RELEASE.md`.
- Agent araçları bağlandı: `cluster_status`, `remote_execute_task` (`agents/tools/remote_tool.rs`) ve `workflow_start`, `workflow_status`, `workflow_list` (`workflows/agent_tool.rs`); `bridge/api/task.rs::append_task_tools` içinde kayıtlı. `remote_execute_task` `MEKANZEKA_CLUSTER_TOKEN` yoksa reddeder (fail-closed) ve her çağrıda onay ister.
- FRB köprüsü: `terminal_shell_open`, `terminal_shell_run`, `terminal_shell_close` (Dart tarafı Actions codegen #5 ile üretildi).
- Belgeler: `docs/MIMARI.md`, `docs/GITHUB.md`, `docs/GELISTIRME_VE_CI.md`, `docs/PERFORMANS.md`, `docs/SURUM_DONDURMA.md`; `scripts/freeze_check.sh`.

### Değişti
- Dil: agent paneli (sekmeler, oturum durumları, onay/diff/niyet metinleri) İngilizce/Türkçe oldu. Rust'tan gelen denetim özetleri Türkçe kalır.
- Dil: varsayılan arayüz dili **İngilizce**; Ayarlar → Dil ile English/Türkçe seçilir (tercih saklanır). Giriş ve hesap ekranları yerelleştirildi. Koda gömülü ~500 Türkçe metin henüz taşınmadı (`docs/I18N.md`).
- Giriş: Google düğmesi varsayılan olarak kapalı (`GOOGLE_SIGNIN_ENABLED=true` derleme bayrağıyla açılır); yapılandırılmamış Google girişi artık hata ekranı yerine devre dışı düğme gösterir. GitHub düğmesiyle aynı davranış.
- Lisans: proje **Apache-2.0** altında yayımlanır. `LICENSE` ve `NOTICE` eklendi; alt crate'ler (`mekanzeka-terminal`, `mekanzeka-intent`, `mekanzeka-workspace`) MIT'ten Apache-2.0'a hizalandı. Kök crate ve SDK'lar zaten Apache-2.0'dı.
- Belgeler: İngilizce `README.md` ve Türkçe `README.tr.md` eklendi; ekran görüntüleri `docs/images/`.
- `WorkflowEntry` / `WorkflowRegistry` tek tanıma indirildi (`workflows::agent_tool`); `bridge::agent` yeniden dışa açar (katman kuralı: `workflows`, `bridge`'i import edemez).
- `HttpTransport::send_to` `pub(crate)`; `remote_tool` karar mantığı saf fonksiyona çıkarıldı (testlerde `std::env::set_var` kullanılmaz; edition 2024'te `unsafe`).
- `bench.yml`: `actions/cache@v5`, `actions/upload-artifact@v5` (Node 20 uyarısı).

### Düzeltildi
- `mekanzeka-terminal/CHANGELOG.md`: 0.8.9 girdisi doğru sıraya taşındı. (0.9.1 girdisi hiç yazılmamış.)
- Kullanılmayan ölü dosya kopyaları temizlendi (`path.confinement.rs`, `*.orig`).

### Güvenlik
- Yol hapsi: workspace yazma yolu fd-göreli + `O_NOFOLLOW` (TOCTOU Faz 1–3, bkz. `docs/TOCTOU_TASARIM.md`).
- `wasmtime` `default-features = false`: `zstd` zincirindeki advisory'ler bağımlılık ağacından çıktı; `deny.toml` `ignore = []`.

### Doğrulama (2026-11-02/03)
- Termux: `cargo test` 626 geçti, `cargo clippy --all-targets -D warnings` temiz (modül bağlamadan önce); bağlama sonrası `cargo check` + `cargo fmt` temiz.
- Actions: FRB codegen #5 başarılı; bench ilk çalışması başarılı (taban çizgisi kaydedildi).
- **Bekleyen:** bağlama sonrası `cargo test`/`clippy`, `ci.yml` tam yeşil, `flutter analyze/test`, uçtan uca GitHub akışı.
