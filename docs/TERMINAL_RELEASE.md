# mekanzeka-terminal 0.9.5 (0.9.4 tabanlı) + Yeniaet entegrasyonu — tek release notu

Crate ve host adaptörü **birlikte** sürümlenir. Bu belge ikisinin tek kaynağıdır.

| Bileşen | Sürüm | Not |
|---|---|---|
| `mekanzeka-terminal` (crate) | 0.9.5 (0.9.4 + PTY rlimit) | `Cargo.toml` = README başlığı = `lib.rs` başlığı = CHANGELOG üst girdisi (`tests/version_sync.rs` zorlar) |
| Host adaptörleri | 0.9.4 paketinden, 0.9.5 ile uyumlu | `agents/tools/terminal_tool.rs`, `agents/tools/user_terminal.rs` |
| FRB köprüsü | **yeniden üretilmeli** | `scripts/generate_bridge.sh` (yeni uçlar aşağıda) |

## Doğrulama durumu (dürüst)

Bu değişiklikler **derlenmeden ve test koşulmadan** hazırlandı (hazırlama ortamında crates.io erişimi yoktu).
Yapılanlar: söz dizimi denetimi (`rustfmt`), host ↔ crate API uyumunun statik karşılaştırması
(trait imzaları, hata türleri, audit varyantları, import'lar). Yapılmayanlar: `cargo build/test/clippy`,
`flutter analyze/test`, FRB kod üretimi. **Kabul öncesi** Termux/CI'da:

```bash
cargo test -p mekanzeka-terminal && cargo clippy -p mekanzeka-terminal --all-targets -- -D warnings
cargo test --lib terminal && cargo clippy --all-targets -- -D warnings
bash scripts/generate_bridge.sh          # yeni köprü uçları için
cd flutter_app && flutter analyze && flutter test
```

## Ne değişti

### 1. Ürün entegrasyonu
- Crate 0.6.0 → 0.9.5 (0.9.4 + PTY rlimit); adaptörler 0.9.4 sürümüyle değiştirildi; kök `Cargo.lock` girdisi (`libc`, `tracing`) güncellendi.
- Köprü (`bridge/api/terminal.rs`): `terminal_surface()`, `terminal_shell_open(confirmed)`, `terminal_shell_run(session_id, line, confirmed)`, `terminal_shell_close(session_id)`.
- Kullanıcı terminali aracı artık **süreç boyunca tek örnek** (önceden her çağrıda yeni araç kuruluyordu → shell oturumu kaybolurdu).
- Flutter: `features/terminal/domain/terminal_menu.dart` — menü yalnız Rust'ın bildirdiği yetenekten türer.
  Mobil: Execute + builtin listesi + git akışı, Shell yok. Masaüstü: Execute + "Shell aç" (onay şart; Rust da zorlar).
  Mobilde `date`/`whoami` gibi builtin olmayan hızlı komut çipleri artık gösterilmez.

### 2. Güvenlik
- `terminal.shell` audit yolu host'ta varsayılan (`user_terminal::shell_*`); agent'ın erişebildiği tek yol `AgentTool::invoke` = **argv** (ham shell string'i yok; `shell_*` yalnız kullanıcı terminalinden çağrılır).
- Kalıcı shell için yeni politika kuralı: `export/source/./alias/trap/ulimit/set/…` reddedilir (PATH/alias/limit kurcalama, dosyayı kod olarak çalıştırma).
- Workspace confinement `invoke`, `assess_call`, `assess_shell_line` ve köprü `check` yollarının hepsinde çalışır (değişmedi, kapsam doğrulandı).

### 3. Kaynak kontrolü
- PTY çocuğuna `RLIMIT_CPU` / `RLIMIT_AS` (`PtyLimits::max_cpu_time`, `max_address_space_bytes`), Linux/Android, `prlimit(pid)` ile spawn sonrası.
  `portable-pty` pre-exec kancası sunmadığı için küçük bir pencere vardır; CPU süresi kümülatif, `RLIMIT_AS` ileriye dönük olduğundan sınır sonrası her şeye uygulanır.
  Desteklenmeyen platformda **açık `Unsupported`**; uygulama başarısız olursa çocuk öldürülür.
- Hâlâ yok: cgroup/gerçek RSS, Windows Job Objects (açık sınırlama olarak kalır).

### 4. Operasyonel sertlik
- Yeni audit olayı `TerminalLimitExceeded { tool_name, limit: timeout|output|admission, detail }`; `run` ve `shell_*` yollarında yazılır, UI özetinde `terminal_limit_exceeded` olarak görünür.
- CI: `terminal-matrix` (linux/macOS/Windows; macOS/Windows deneysel — "unsupported → açık hata" sözleşmesi) ve `terminal-store-mode` (CONSTRAINED simülasyonu).

### 5. Sürüm hijyeni
- README / `lib.rs` başlıkları 0.9.2'de kalmıştı → 0.9.5. `tests/version_sync.rs` bunu CI'da kırar hâle getirir.
- Adaptör paketindeki `INSTALL.md` "0.8.4" diyordu → bu belge ve aşağıdaki kurulum adımları güncel.

## Bilinen açıklar / sonraki işler
- FRB üretilmiş dosyalar (`frb_generated.rs`, `lib/src/rust/**`) elle düzenlenmedi; yeni köprü uçları için yeniden üretim şart.
- Dart tarafında shell oturumu servis yöntemleri (`shellOpen/Run/Close`) yeniden üretimden **sonra** `FrbTerminalService`'e bağlanmalı; menü modeli ve kısıtlı-mod çipleri bundan bağımsız çalışır.
- Agent/policy'den yapılandırılabilir limit ve admission değerleri (madde 3 son satırı): `PtyLimits`/`ManagerLimits` hâlâ kodda varsayılanla kurulu; host'ta bir `TerminalLimitsConfig` (JSON politika dosyası yanına) eklenmeli.
- Uzun oturum: reconnect / crash recovery / buffer-metrics'in UI'ye yansıması yapılmadı (crate `TerminalMetricsSnapshot` ve `BufferStats` sunuyor; köprü ucu gerekli).
- Persistent shell'de TOCTOU pencereleri (`path_confinement.rs` başlığı) ve "program kendi başına dışarı açar" sınırı sürüyor; tam hapis için OS sandbox gerekir.

## Kurulum (güncel)

```text
Yeniaet/
  mekanzeka-terminal/                    ← 0.9.5 crate (tests/version_sync.rs dahil)
  src/agents/tools/terminal_tool.rs     ← 0.9.4 paketinden adaptör
  src/agents/tools/user_terminal.rs     ← 0.9.4 paketinden adaptör + limit audit
  src/bridge/api/terminal.rs, src/bridge/types.rs, src/bridge/api/helpers.rs
  src/logging/audit.rs, src/security/command_policy.rs
  flutter_app/lib/features/terminal/**, flutter_app/test/terminal_menu_test.dart
  .github/workflows/ci.yml
  Cargo.lock
```
