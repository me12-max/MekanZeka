# İş listesi (kalıcı)

Oturum görev listesi kapanınca kaybolur; bu dosya repoda kalır. Bir iş bitince `[x]` yapın.
Öncelik: **mobil önce, desktop birlikte adım adım**. Sıra: A → B → C → D.

Durum notu (2026-10-31): `mekanzeka-terminal` 0.9.5 + adaptörler Termux'ta doğrulandı
(crate 48+3 test, `cargo test --lib terminal` 40 test, `cargo clippy --all-targets -D warnings` temiz).
Flutter/FRB/CI doğrulaması Actions limiti nedeniyle **bekliyor**.

## A. mekanzeka-terminal — Flutter tarafı
- [x] `terminal_menu.dart` (surface → menü) + `terminal_menu_test.dart`
- [x] Terminal ekranı hızlı komut çipleri menüden (mobilde yalnız builtin + git)
- [ ] **FRB yeniden üretimi** (`scripts/generate_bridge.sh` / `frb_codegen.yml`) ve üretilen dosyaların commit'i
- [ ] `FrbTerminalService`: `shellOpen / shellRun / shellClose` (köprü üretildikten sonra)
- [ ] Masaüstü: "Shell aç" onay diyaloğu → `terminal_shell_open(confirmed: true)`; kapatma/yeniden bağlanma
- [ ] Mobil: Shell girişi hiç gösterilmez; git akışı (status/log/diff → add/commit onaylı)
- [ ] Limit ihlali (`terminal_limit_exceeded`) ve audit olaylarının UI'da gösterimi
- [ ] Uzun oturum: buffer/metrics (`BufferStats`, `TerminalMetricsSnapshot`) için köprü ucu + UI
- [ ] APK derlemesi (`build_apk.yml`): `l10n.yaml` (gen_localizations) ve `sentry_flutter` Kotlin 1.6 hatası giderilecek (sentry_flutter ^10 + minSdk 26) → Actions'ta doğrula
- [ ] `flutter analyze`, `flutter test`, `architecture_test.dart` Actions'ta yeşil
- [ ] Actions'ta yeni `terminal-matrix` / `terminal-store-mode` işleri yeşil (macOS/Windows deneysel)

## B. Rust güvenliği
- [x] (kod hazır, Termux testi bekliyor) Terminal limit/admission değerlerini policy dosyasından yükle (`PtyLimits`, `ManagerLimits`, `ExecutionLimits`)
- [x] TOCTOU: workspace dirfd + `openat(O_NOFOLLOW)` ile yazma (`security/path_confinement.rs` başlığı, pencereler A–D)
      not:"Faz 1-2-3 yapıldı, Faz 2-3 sırada, bkz. docs/TOCTOU_TASARIM.md"
- [x] `command_policy` ve `path_confinement` için değişmez/rastgele testler (`tests/security_invariants_tests.rs`, Termux'ta doğrulandı)
- [x] **cargo-deny ilk rapor (2026-10-31)**: 15 advisory + 1 lisans + 1 wildcard hatası.
      Adımlar: (1) `cargo update -p rustls -p rustls-webpki -p webpki-roots -p tokio -p wasmtime`
      (2) kök `Cargo.toml [package]`'a `publish = false` (3) zstd advisory'leri geçici `ignore`; kalıcı çözüm: wasmtime `default-features = false` (cache'siz) (4) yeniden `cargo deny check` (5) `continue-on-error` kaldır.
      "zstd ignore'ları geçici, wasmtime cache'siz yapılandırma ile kaldırılacak"
- [x] `cargo-deny`: `deny.toml` + CI işi eklendi (bilgilendirici). İlk raporu oku → lisans listesini netleştir → `continue-on-error` kaldır
- [x] MSRV kontrolü
- [x] Persistent shell: `cd` sonrası göreli yol çözümü için oturum-cwd takibi
- [x] Audit: sınıflandırmayı metinden (`classify_limit_error`) tipli hataya taşı
- [x] Wasmtime default-features = false (cache'siz) → zstd ignore'larını sil.

## C. GitHub — modelin commit + PR'ı uygulama üzerinden otomatik yapması  ⚠️ YARIM KALDI
Durum: kod var (`github/{client,extras,guard,util}.rs`, araçlar `github_push_tool`, `github_pr_tool`,
`github_repo_tool`, `github_tool`; Flutter `features/github`). **Uçtan uca test edilmedi** (Actions limiti doldu).
- [ ] Gerçek bir test reposunda uçtan uca: dal oluştur → dosya(lar) commit → PR aç → (varsa) workflow tetikle
- [x] Ağ çağrılarını sahte HTTP sunucusuyla test et (limit/ağ gerektirmeyen yerel testler: `put_file`, `ensure_branch`, `create_pr`, hata kodları, 404 ipuçları)
- [x] Çok dosyalı değişiklik: dosya başına ayrı commit mi atılıyor? (`put_file` incelenecek) Tek commit için Git Data API (tree + commit + ref) değerlendirilecek
- [x] Onay akışı: model push/PR istediğinde Governor → onay diyaloğu → audit zinciri (hangi araç High risk, hangisi Ask)
- [x] `guard.rs`: korumalı dal, hassas yol, CI-hassas yol, sır taraması — modelin her yazmasında devrede olduğunu test ile kanıtla
- [x] PR gövdesi/başlığı: model çıktısının sır taramasından geçmesi; commit mesajı biçimi
- [ ] Hata/ratelimit/yeniden deneme davranışı ve kullanıcıya açık hata metinleri
- [x] Token yalnızca bellekte + `flutter_secure_storage`; açılışta `set_github_config` yeniden verilir — yeniden başlatma testi
- [ ] Flutter: Ayarlar → GitHub akışı, bağlantı testi, PR sonucunun (URL) sohbet/agent ekranında gösterimi
- [x] Android `build_apk.yml` / `ci.yml` etkileşimi: agent'ın değiştirebildiği `.github/**` zaten CI-hassas sayılıyor mu, doğrula
- [x] GITHUB.md yaz (taslak 2026-11-02; Flutter/uçtan uca doğrulamadan sonra gözden geçir)
- [x] GELISTIRME_VE_CI.md yaz (taslak 2026-11-02; komutlar Termux'ta doğrulanacak)

## D. Desktop (mobil önce, ama birlikte ilerlenir)
- [ ] Hedef platform listesini netleştir (Linux / Windows / macOS?)
- [ ] Windows: Job Objects (CPU/RAM/process-tree), ConPTY davranışı; şimdilik limitler açık `Unsupported`
- [ ] Linux: istenirse cgroup v2 / gerçek RSS limiti
- [ ] macOS: rlimit/izolasyon yolu
- [ ] Desktop Flutter: terminal paneli + OpenShell akışı (A maddesiyle ortak)
- [ ] Desktop CI matrisi (macOS/Windows "experimental" → zorunlu)
- [ ] Windows terminal-matrix: 9 test düşüyor (`echo` çıktısı `\r\n`, ConPTY `The handle is invalid (os error 6)`). Normalizasyon ya da `#[cfg(unix)]`
- [ ] Windows'ta cd hedefi \ içerdiği için şimdilik reddediliyor. Desktop Windows işinde çözülmeli.
## E. Hijyen
- [x] `mekanzeka-terminal/CHANGELOG.md` girdi sırası düzeltildi (0.8.9 bloğu 0.8.8'in üstüne taşındı, 2026-11-02). Not: 0.9.1 girdisi hiç yok
- [ ] Release notu `docs/TERMINAL_RELEASE.md` her terminal sürümünde güncellenir; `version_sync` testi korunur
- [x] `src/security/path.confinement.rs` ve `path_confinement.rs.orig` kopyaları (ölü dosya) temizlensin (2026-11-02, `cleanup.sh`)
- [x] Bağlanmamış modüller bağlandı (2026-11-02, **Termux'ta derleme/clippy bekliyor**): `remote_tool` (`cluster_status`, `remote_execute_task`) ve `workflows::agent_tool` (`workflow_start/status/list`) `bridge/api/task.rs::append_task_tools`'a kayıtlı; `WorkflowEntry/WorkflowRegistry` tek tanım (workflows), `bridge::agent` yeniden dışa açar; `HttpTransport::send_to` `pub(crate)`; remote testleri `set_var`'sız (edition 2024'te unsafe)
- [ ] `flutter_app/lib/ui/views/diff/diff_view.dart` kullanılmıyor (Faz 3d bekliyor)
- [x] `CHANGES.md` (eski "Faz 1 / Adım 5a" notu) `docs/arsiv/FLUTTER_FAZ1_ADIM5A_NOTU.md`'ye taşındı; sürüm geçmişi artık kökteki `CHANGELOG.md`'de (2026-11-03). Repoda eski `CHANGES.md` kaldıysa silin

## F. Rust dondurma (bkz. `docs/SURUM_DONDURMA.md`)
- [x] Bench ilk ölçümü alındı, `docs/PERFORMANS.md` yazıldı (2026-11-02/03); `bench.yml` eylem sürümleri v5'e çıkarıldı
- [x] `docs/MIMARI.md`, `CHANGELOG.md`, `scripts/freeze_check.sh` yazıldı
- [x] Termux: `bash scripts/freeze_check.sh` (cargo dahil) → **14 geçti, 0 kaldı** (2026-11-03)
- [x] `src/frb_generated.rs` Dart ile aynı codegen çıktısına getirildi (G6 geçti)
- [x] Actions: `Rust CI` #70 + `Build Android APK` #70 yeşil (`81a09ad`); `deny` işi zorunlu yapıldı (`continue-on-error` kaldırıldı, 2026-11-03)
- [x] Bench ikinci çalışma: sapmalar makine değişimiyle açıklandı (`PERFORMANS.md` §4); atomik yollar izleme listesinde
- [ ] Gerçek repoda uçtan uca GitHub akışı (G10) ya da "deneysel" notuyla taşıma kararı
- [ ] Etiket: `rust-freeze-YYYYMMDD` (yalnız yukarıdakiler bittikten sonra)
