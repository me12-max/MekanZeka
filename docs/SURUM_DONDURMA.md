# Sürüm dondurma (Rust tarafı)

**Durum (2026-11-03): DONDURULMADI — yalnız G10 (uçtan uca GitHub) açık.** G1–G6, G8, G9 kanıtlandı (§3).
Bu belge, dondurmanın **ne anlama geldiğini, hangi kanıtla yapıldığını ve nasıl geri açıldığını** tanımlar.
Bir şey "dondu" demek için kapıların çıktısı gerekir; bu belgenin kendisi dondurma kanıtı değildir.

## 1. Dondurma ne demek

Rust çekirdeği (`src/`, `mekanzeka-terminal`, `mekanzeka-intent`, `workspace_core`) için **özellik dondurması**:

- Yeni özellik, API/FRB imza değişikliği, bağımlılık yükseltmesi (güvenlik düzeltmesi hariç) **kabul edilmez**.
- Kabul edilenler: (a) güvenlik düzeltmesi, (b) hatalı davranış düzeltmesi + regresyon testi, (c) belge düzeltmesi, (d) test ekleme.
- Her kabul edilen değişiklik §4 sürecini izler ve §3 kapılarını yeniden geçmelidir.
- Flutter tarafı ayrı ilerleyebilir, **ancak FRB köprüsüne dokunan her değişiklik Rust'ı da açar** (aşağıda).

## 2. Kapsam ve "dondurulan yüzey"

| Yüzey | Kaynak | Değişirse |
|---|---|---|
| FRB köprü uçları | `src/bridge/api/*.rs` (`pub fn`) | Codegen yeniden çalışır; Rust + Dart **birlikte** commit edilir |
| Araç adları/argümanları | `AgentTool::name()` / `description()` (`gh_*`, `task_*`, `workspace_*`, `terminal`, `cluster_status`, `remote_execute_task`, `workflow_*`) | Model davranışını değiştirir → güvenlik gözden geçirmesi |
| Politika varsayılanları | `security/*`, `github/guard.rs` sabitleri | `GUVENLIK_MODELI.md` §11 satırı + test güncellenir |
| Kalıcı biçim | `persistence/*` modelleri | Geriye uyumluluk notu zorunlu |

## 3. Dondurma kapıları

Hepsi tek komutla: `bash scripts/freeze_check.sh` (Termux veya Linux, repo kökünde). Betik değiştirmez, yalnız denetler.

| # | Kapı | Nasıl kanıtlanır | Durum |
|---|---|---|---|
| G1 | Biçim + lint | `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings` | ✓ Termux 2026-11-03: `freeze_check.sh` fmt + clippy `-D warnings` geçti |
| G2 | Birim/entegrasyon testleri | `cargo test --all-targets` (626 geçti, bağlama öncesi) + `-p mekanzeka-terminal` + `-p mekanzeka-intent` | ✓ Termux 2026-11-03: `cargo test` (tüm hedefler), `-p mekanzeka-terminal`, `-p mekanzeka-intent` geçti |
| G3 | Android arka ucu | `cargo test --no-default-features --features backend-wasmi` | ✓ Termux 2026-11-03: `cargo test` (backend-wasmi) geçti |
| G4 | Mimari kuralları | `architecture_tests` (G2 içinde) | ✓ `architecture_tests` G2 içinde geçti (yeni `agents → remote` kenarı döngü yaratmadı) |
| G5 | Bağımlılık güvenliği | `cargo deny check` + `cargo audit` | ✓ `cargo deny check` geçti (Termux). CI `deny` işinde `continue-on-error` kaldırılmalı |
| G6 | FRB tutarlılığı | `freeze_check.sh` §1: Rust/Dart içerik özeti eşit + her `bridge/api` ucu `frb_generated.rs`'te | ✓ Dart ve Rust içerik özeti eşleşti, tüm `bridge/api` uçları `frb_generated.rs`'te (2026-11-03) |
| G7 | CI yeşil | `ci.yml` (fmt, clippy, test, terminal-matrix[linux], terminal-store-mode, test-wasmi, msrv, audit) | ✓ `Rust CI` #70 ve `Build Android APK` #70 yeşil (commit `81a09ad`, 2026-11-03). `deny` işi zorunlu yapıldı |
| G8 | Belge tutarlılığı | `freeze_check.sh` §4: kırık bağlantı ve yer tutucu yok | ✓ `freeze_check.sh` §4 geçti |
| G9 | Performans taban çizgisi | `PERFORMANS.md`: iki çalışma; mutlak değil **göreli oran** ve aynı-bölge tekrarı esas | ✓ Bench 2 kez koştu; 2. çalışmadaki sapmalar makine değişimiyle açıklandı, göreli oranlar tutarlı (`PERFORMANS.md` §4). Atomik yollar izleme listesinde |
| G10 | Uçtan uca GitHub akışı | Gerçek test reposunda dal → commit → PR (`GITHUB.md` §7) | **Yapılmadı** (bilinen açık) |

**Kapı geçmeden dondurma ilan edilmez.** G10 bilinçli olarak "açık risk" olarak taşınabilir; bu durumda dondurma notuna
açıkça yazılır ve GitHub araçları sürüm notunda "deneysel" işaretlenir.

## 4. Dondurma ve geri açma süreci

**Dondurma**
1. `bash scripts/freeze_check.sh` → çıkış kodu 0, çıktı kaydedilir (PR/commit mesajına yapıştırılır).
2. Actions'ta `ci.yml` aynı commit'te yeşil.
3. `docs/IS_LISTESI.md` ve bu belgenin "Durum" satırı güncellenir (tarih + commit).
4. Etiket (repo sahibi): `git tag -a rust-freeze-YYYYMMDD -m "Rust çekirdek dondurma"` ve `git push origin rust-freeze-YYYYMMDD`.

**Dondurulmuş dalda değişiklik**
1. Gerekçe: güvenlik / hata / belge / test (§1). Aksi reddedilir.
2. Değişiklik + test + ilgili belge satırı **aynı PR'da**.
3. `freeze_check.sh` yeniden; FRB uçlarına dokunulduysa codegen (`frb_codegen.yml`) ve Dart + Rust birlikte.
4. `CHANGELOG.md` "Düzeltmeler" altına tek satır.

**Geri açma:** yalnız repo sahibinin kararıyla; sebep ve tarih bu belgeye yazılır, etiket silinmez (yeni etiket açılır).

## 5. Dondurma sırasında taşınan bilinen sınırlar

Kaynak: `GUVENLIK_MODELI.md` §8 ve `IS_LISTESI.md`. Dondurma bunları **çözmez**, görünür tutar:

- Windows: Job Object (CPU/RAM/süreç ağacı) ve fd-göreli yazma yok; limitler açıkça `Unsupported`; `cd` hedefinde `\` reddedilir.
- macOS/Windows terminal-matrix işleri deneysel (Windows'ta 9 test düşüyor).
- `remote_execute_task` yalnız **teslim** garantisi verir (uzak tamamlanma doğrulanmaz).
- WASM zaman aşımı çalışan native iş parçacığını zorla durdurmaz (`wasmi_engine.rs` notu).
- GitHub: yeniden deneme politikası ve tüm hata metinleri gözden geçirilmedi; uçtan uca doğrulama yok.
- Ölçüm kapsamı dışı: WASM yürütme süresi, kalıcılık G/Ç, ağ gecikmesi, bellek, ARM cihaz performansı (`PERFORMANS.md` §3).
