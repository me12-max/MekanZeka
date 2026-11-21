# Terminal (mekanzeka-terminal + host entegrasyonu)

> **Doğrulama durumu (2026-11-01):** Crate 0.9.5 ve host adaptörleri Termux'ta doğrulandı (crate testleri,
> `cargo test --lib terminal`, gerçek PTY testleri, clippy temiz). **Actions'ta bekleyen:** FRB yeniden üretimi,
> Flutter tarafı (`FrbTerminalService.shell*`, "Shell aç" diyaloğu), `terminal-matrix` / `terminal-store-mode` CI işleri.
> Güvenlik gerekçeleri için `docs/GUVENLIK_MODELI.md`; sürüm/yayın notu için `docs/TERMINAL_RELEASE.md`.

---

## 1. Parçalar

| Parça | Konum | Rol |
|---|---|---|
| **Crate** `mekanzeka-terminal` 0.9.5 | `mekanzeka-terminal/` | Oturum yöneticisi, süreç/PTY arka uçları, yerleşik (builtin) komutlar, kaynak limitleri, olay/metrik |
| **Ajan adaptörü** | `src/agents/tools/terminal_tool.rs` (`TerminalAgentTool`) | Crate'i Governor → Onay → Audit hattına bağlar; politika, yol hapsi, `cd` takibi, limit yapılandırması |
| **Kullanıcı terminali** | `src/agents/tools/user_terminal.rs` | Kullanıcının yazdığı komutlar: ayrıştırma, politika, denetim izi |
| **Köprü** | `src/bridge/api/terminal.rs` | Flutter'a açılan uçlar |
| **Git builtin** | `src/agents/tools/git_builtin.rs` | Süreç başlatamayan ortamlarda `git` |
| **Menü** | `flutter_app/lib/features/terminal/domain/terminal_menu.dart` | Rust'ın bildirdiği yetenekten menü üretir |

Crate ve adaptörler **birlikte sürümlenir** (`docs/TERMINAL_RELEASE.md`; `mekanzeka-terminal/tests/version_sync.rs`
README başlığı, `lib.rs` başlığı ve CHANGELOG üst girdisini `Cargo.toml` sürümüne bağlar).

---

## 2. Yürütme kipleri ve yetenek yüzeyi

`ExecutionMode`:

- **Process** — gerçek süreç başlatır (masaüstü, Termux). PTY ile etkileşimli shell mümkün.
- **Embedded** — süreçsiz; yalnız kayıtlı **yerleşik komutlar** (`ls`, `pwd`, `help`, `git`…). Play Store/iOS gibi
  süreç başlatmanın yasak/anlamsız olduğu ortamlar.

Seçim: `MEKANZEKA_TERMINAL_MODE=process|embedded` ile zorlanabilir; yoksa platformdan algılanır. Testlerde algılama
yerine `Process` sabittir (ortam değişkeni testleri etkilemesin).

**Yüzey (`terminal_surface()`):** `TerminalSurface` capabilities (süreç? PTY? etkileşimli?) + kayıtlı builtin
kataloğunu bildirir. UI ve ajan `help` çıktısını ayrıştırmaz, bu anlık görüntüyle karar verir.

**Menü kuralları (Flutter, `buildTerminalMenu`)** — kural *yeteneğe* bağlıdır, platform adına değil:

| Yetenek | "Komut çalıştır" | "Shell aç" | Hızlı çipler | Git akışı |
|---|---|---|---|---|
| Süreç **ve** PTY (masaüstü, Termux) | evet | evet (**onaylı**) | `ls pwd date whoami` | `git status`, `git log -n 5`, `git diff` |
| Süreç var, PTY yok | evet | yok | `ls pwd date whoami` | git |
| Yalnız builtin (kısıtlı: Play Store/iOS, `Embedded`) | evet (builtin) | **yok** | kayıtlı olanlar: `ls pwd help` | `git` builtin kayıtlıysa |

Kısıtlı kipte `OpenShell` Rust tarafında da `Unsupported` ile reddedilir (UI'a güvenilmez). Menü yalnız Rust'ın
bildirdiği yetenekten türediği için mobil/masaüstü ayrımı için ayrı bir "platform" koşulu yoktur.

---|---|---|---|---|
| Masaüstü (süreç + PTY) | evet | evet (**onaylı**) | `ls pwd date whoami` | `git status`, `git log -n 5`, `git diff` |
| Mobil/Termux (süreç, PTY yok) | evet | yok | yalnız builtin'ler | git |
| Kısıtlı (yalnız builtin) | builtin | yok | `ls pwd help` (kayıtlıysa) | `git` builtin varsa |

---

## 3. Execute ve OpenShell

| | **Execute** (tek seferlik) | **OpenShell** (kalıcı kabuk) |
|---|---|---|
| Giriş | `argv` listesi (`["git","status"]`) | Tek satır metin |
| Kim çağırabilir | ajan + kullanıcı | **yalnız kullanıcı terminali** (ajan yolu argv'dir) |
| Kabuk yorumu | **yok** — `&& ; $()` düz argüman | alt küme; meta karakterler **reddedilir** |
| Platform | süreç/builtin | yalnız masaüstü (Process + PTY) |
| Onay | politikaya göre | `confirmed: true` şart (UI diyaloğu; Rust da zorlar) |
| Denetim adı | `terminal` | `terminal.shell` |
| Durum | oturum her çağrıda yaratılıp silinir | oturum açık kalır; dizin izlenir |

**Kullanıcı satırı → argv:** `user_terminal::split_command_line` tek/çift tırnak ve `\` kaçışını destekler;
tırnak içinde boşluk korunur; kapanmamış tırnak hata verir.

**OpenShell reddedilenleri:** kontrol karakterleri (satır sonu dâhil); kabuk meta karakterleri (`&` `|` `;` `$`
`>` `<` `(` `)` `{` `}` `[` `]` `*` `?` `~` `!` `#` `\`, tek/çift tırnak ve ters tırnak); kabuk durumunu değiştiren sözcükler (`export source . alias unalias trap unset set ulimit umask
hash enable declare typeset local readonly shopt setenv read history fc coproc pushd popd dirs builtin`).
Gerekçe: bir boşluk-bölme kabuk ayrıştırıcısı değildir; kaçışlar/genişlemeler asıl çalışanı değiştirebilir.
Alt küme bilerek küçüktür.

**Akış (shell):** `shell_open` → (PTY açılır, istem boşaltılır, oturum dizini = çalışma alanı kökü) →
`shell_run` (satır → politika → yol hapsi → `RunUntilIdle`) → `shell_close` (Kill + Remove).
`shell_run_once` bunları tek çağrıda yapar.

---

## 4. Komut politikası (`CommandPolicy`)

Karar sırası **Deny > Allow > Ask**; bilinmeyen her şey `Ask` (fail-safe).

- **Deny** (kesin ret): kabuklar ve yorumlayıcılar (`sh bash python perl node …`, yolla ya da sürüm sonekiyle
  çağrılsa da: `python3.11`, `BASH.EXE`), başka programı çağıranlar (`env xargs nohup timeout sudo su awk time command
  exec eval …`), `find -exec/-delete`, `git -c` ve benzeri yapılandırma enjeksiyonu, kabuk-durum sözcükleri.
- **Allow** (onaysız): yerleşik varsayılanda `git` için `status diff log show rev-parse ls-files` ve dosya açmayan
  `ls pwd echo date uname whoami`. Yalnız **çıplak program adı** için geçerli
  (`./git`, `/tmp/x/git` Allow olmaz); alt-komut `arguments[1]` olmalı (`git -C x status` kuralı eşleştirmez);
  `unless_args_prefix` (örn. `git diff --output=…`) kuralı iptal eder.
- **Ask:** geri kalan her şey — ör. `git commit`.

**Özelleştirme:** `MEKANZEKA_COMMAND_POLICY=/yol/policy.json` yerleşik varsayılanı **tamamen yerine geçirir**.
Dosya okunamaz/geçersizse yerleşik varsayılan kullanılır ve uyarı loglanır. Şema (`deny` / `allow` listeleri):

```json
{
  "deny":  [ { "reason": "…", "programs": ["curl"], "programs_prefix": ["mkfs."],
               "args_any": ["--exec"], "args_prefix_any": ["--config-env"] } ],
  "allow": [ { "programs": ["git"], "subcommands": ["status", "log", "diff"],
               "unless_args_prefix": ["--output="] } ]
}
```

Koşulsuz bir `deny` kuralı (ne program ne argüman koşulu) yazım hatası sayılır ve **yok sayılır**.

**Sınır:** kara liste kapsayıcı değildir; asıl güvence varsayılanın `Ask` olmasıdır. `Ask`'la onaylanan
bir program OS düzeyinde hapsedilmez (bkz. `docs/GUVENLIK_MODELI.md` §8).

---

## 5. Yol hapsi ve oturum dizini

Terminal çalışma alanı kökünde koşar (`HOME` de oradadır). Yol-benzeri her argüman kökten (ya da oturum
dizininden) çözülür; kök dışına çıkan reddedilir:

- mutlak yollar (`/etc/passwd`; kök içindeki mutlak yol serbest), `..` ile kaçış, `~`;
- **sembolik bağlar bileşen bileşen izlenir** — dışarı işaret eden, kırık ya da `link/..` ile dışarı çıkan bağ ret;
- çıplak isimler de çözülür (`touch kacis`, `kacis` dışarı işaret eden bir symlink ise reddedilir);
- `echo date uname whoami pwd` gibi dosya açmayan programların argümanı serbest; `git commit -m "…"` mesajı serbest
  metindir; `--secenek=/yol` değeri denetlenir.

**Kalıcı shell'de `cd`:**

1. Göreli yollar oturumun **gerçek** dizinine göre çözülür (kökten çözmek, `cd alt` sonrası `alt/` içindeki
   dışarı işaret eden bir symlink'i kaçırırdı).
2. `cd` hedefini **ana makine** çözer: kök içinde, var olan bir **dizin** olmalı. Kabuğa `cd <mutlak yol>`
   gönderilir (CDPATH/HOME/`cd -` etkisizleşir). Argümansız `cd` = çalışma alanı kökü.
3. `cd -`, `cd` seçenekleri, birden çok argüman, dosya/olmayan yol, kök dışı hedef → reddedilir.
4. `cd`'den sonra `pwd -P` ile kabuğun gerçek dizini **doğrulanır**; doğrulanamazsa dizin *belirsiz* işaretlenir ve
   yeni bir `cd` yapılana kadar diğer komutlar `reddedildi: oturum dizini doğrulanamadı` ile reddedilir.
5. Hedef yolda boşluk/meta karakter varsa (`cd` reddedilir). Windows yolları (`\`) bu yüzden şimdilik desteklenmiyor.

**TOCTOU:** string denetimi ile çekirdeğin `open` anı arasında dosya sistemi değişebilir. `invoke` başında ve
`Execute`'tan hemen önce yeniden denetim penceresi daraltır; tam kapanış OS sandbox ister (alt süreçler için).
Ajanın *kendi dosya araçları* ise fd-göreli işlemlerle korunur (`docs/TOCTOU_TASARIM.md`).

---

## 6. Kaynak limitleri

Üç katman:

| Katman | Ne sınırlar |
|---|---|
| **Yönetici (admission)** | eşzamanlı oturum sayısı, eşzamanlı PTY sayısı, `RunUntilIdle` çıktısı, oturum tamponu |
| **PTY (etkileşimli shell)** | toplam çıktı, çalışma süresi, çocuk CPU süresi (`RLIMIT_CPU`), adres alanı (`RLIMIT_AS`) |
| **Execute (tek seferlik)** | zaman aşımı, çıktı boyutu, CPU, adres alanı |

CPU/adres alanı limitleri yalnız **Linux/Android**'de, `prlimit(pid)` ile *spawn sonrası* uygulanır
(`portable-pty` pre-exec kancası sunmaz; çok küçük bir pencere vardır). Desteklenmeyen platformda crate **açık
`Unsupported` hatası** verir (sessiz yok sayma yok); uygulama başarısız olursa çocuk öldürülür.

### Yapılandırma: `MEKANZEKA_TERMINAL_LIMITS=/yol/limits.json`

Tüm alanlar isteğe bağlı; verilmeyen crate varsayılanında kalır:

```json
{
  "max_sessions": 8,
  "max_ptys": 4,
  "max_run_output_bytes": 1048576,
  "max_buffer_bytes": 1048576,
  "pty_max_output_bytes": 67108864,
  "pty_max_runtime_secs": 3600,
  "pty_max_cpu_secs": 600,
  "pty_max_address_space_mib": 16384,
  "exec_timeout_secs": 60,
  "exec_max_output_bytes": 4194304,
  "exec_max_cpu_secs": 30,
  "exec_max_address_space_mib": 16384
}
```

(Değerler örnektir; varsayılanlar crate'tedir — `cargo doc -p mekanzeka-terminal`.)

**Kurallar (fail-safe, `security/terminal_limits.rs`):**
- **Hata limiti ASLA gevşetmez:** dosya bozuk/geçersizse **tamamı** reddedilir, varsayılanlara dönülür (kısmi uygulama yok).
- `0` **geçersizdir** (crate'te 0 = sınırsız; yapılandırmayla sınırsızlık açılamaz).
- Her alanın **sert tavanı** vardır, dosya tavanı aşamaz: `max_sessions` 256, `max_ptys` 64, `*_output_bytes`
  64 MiB (PTY çıktısı 1 GiB, Execute çıktısı 256 MiB), `pty_max_runtime_secs` 24 sa, `exec_timeout_secs` 1 sa,
  CPU 24 sa, adres alanı 1 TiB.
- **Bilinmeyen alan hata** (yazım hatası sessizce yok sayılmaz).
- CPU/adres alanı alanları Linux/Android dışında uyarıyla **atlanır** (aynı dosya platformlar arası paylaşılabilsin).

> **Termux/Android uyarısı — `*_address_space_mib`:** `RLIMIT_AS` çocuğun **mevcut** sanal eşlemelerinden büyük
> olmalıdır. Termux'ta kabuk bile birkaç GB sanal alan eşler; 512 MiB ya da 8 GiB shell'i başlatamadı, 16 GiB
> çalıştı. Küçük değer koyarsanız "limit yüzünden başlamadı" göreceksiniz. Gerçek bellek kullanımını sınırlamak
> için bu alan uygun değildir (RSS/cgroup yok — bkz. §9).

---

## 7. Denetim izi ve hata sınıfları

Kullanıcı terminali her çağrıyı `AuditLog`'a yazar (sabit ajan kimliği `Uuid::nil()`):

- `GovernorDecision { tool_name, decision: allow|deny|requires_approval|error, reason, arguments }`
- `ToolInvoked { tool_name, success, error, arguments, output(özet) }`
- `TerminalLimitExceeded { tool_name, limit: "timeout"|"output"|"admission", detail }`

`tool_name`: `terminal` (Execute), `terminal.shell` (OpenShell). `Ask` + onaysız çağrı iz bırakmaz (henüz karar
verilmedi; UI onay alıp `confirmed: true` ile tekrar çağırır). `Deny` yalnız `GovernorDecision` yazar.

**Limit sınıflaması tiplidir:** `TerminalError` → `LimitClass` (`Timeout` / `Output` / `Admission`). Hata metni
ayrıştırılmaz. `limit_class` içinde joker (`_`) yoktur: crate'e yeni hata varyantı eklenirse **derleme kırılır** ve
sınıf kararı zorunlu olur. `*_typed` çağrıları (`invoke_typed`, `shell_open_typed`, `shell_run_typed`) hata ile
birlikte sınıfı taşır; köprüye giden `String` API'leri değişmedi.

Zincir bütünlüğü ve sınırları: `docs/GUVENLIK_MODELI.md` §6.

---

## 8. Köprü uçları (Flutter)

| Uç | Ne yapar |
|---|---|
| `terminal_surface()` | Yetenekler + builtin kataloğu (menü bunu kullanır) |
| `environment_capabilities()` | Genel ortam yetenekleri |
| `terminal_check_command(line)` | Çalıştırmadan ayrıştır + politika kararı (UI onay metni için) |
| `terminal_run_command(line, confirmed)` | Execute (denetimli) |
| `terminal_shell_open(confirmed)` | Shell oturumu aç → `session_id` (**masaüstü, onaylı**) |
| `terminal_shell_run(session_id, command_line, confirmed)` | Satır çalıştır (boşta bekleme 300 ms, zaman aşımı 30 sn sabit) |
| `terminal_shell_close(session_id)` | Kapat |

Kullanıcı terminali aracı **süreç boyunca tek örnektir** (`OnceLock`); aksi halde her çağrıda yeni araç kurulur
ve shell oturumu kaybolurdu. **Köprü kodu elle düzenlenmez:** uç eklenince `scripts/generate_bridge.sh`
çalıştırılıp üretilen dosyalar commit'lenir (bekleyen iş).

---

## 9. Bilinen sınırlar

- **OS sandbox yok:** onaylanan programlar çalışma alanı dışını kendi başlarına açabilir (Landlock/namespace/Job Object planı).
- **Windows:** Job Objects, ConPTY ve fd-göreli FS yok; `cd` reddedilir; limitler açık `Unsupported`.
- **macOS:** `prlimit` yok → CPU/adres alanı limitleri `Unsupported`.
- **Gerçek bellek (RSS) limiti yok**; `RLIMIT_AS` sanal adres alanıdır. cgroup v2 isteğe bağlı gelecek iş.
- Desktop hedefi şimdilik **yalnız Linux**; diğerleri doğrulanana kadar açık hata verir.
- `terminal-matrix` (macOS/Windows deneysel) ve `terminal-store-mode` CI işleri Actions'ta henüz koşmadı.

---

## 10. Doğrulama

```bash
cargo test -p mekanzeka-terminal && cargo clippy -p mekanzeka-terminal --all-targets -- -D warnings
cargo test --lib terminal               # adaptör + gerçek PTY testleri
cargo test --lib user_terminal          # denetim/limit sınıflaması
cargo test --lib terminal_limits        # yapılandırma kuralları
cargo test --lib path_confinement       # yol hapsi + oturum dizini
cargo test --lib security_invariants    # rastgele/değişmez güvenlik testleri
cargo clippy --all-targets -- -D warnings
```

Sorun giderme:
- `onay gerekli: …` → UI `confirmed: true` ile yeniden çağırmalı (politika `Ask`).
- `reddedildi: … çalışma alanının dışına çıkıyor` → göreli yol kullan; symlink'in hedefini kontrol et.
- `reddedildi: oturum dizini doğrulanamadı` → `cd` ile dizini yeniden ayarla.
- Shell hiç açılmıyor → `*_address_space_mib` çok küçük olabilir (§6 uyarısı).
- `OpenShell bu ortamda yok` → mobil/kısıtlı kip; bilinçli. Git için Execute kullan.
