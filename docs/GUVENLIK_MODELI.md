# Güvenlik modeli (Rust tarafı)

> **Doğrulama durumu (2026-11-01):** Termux'ta `cargo test` 626 test geçti, `cargo clippy --all-targets -- -D warnings`
> temiz, `cargo deny check` (advisories/bans/licenses/sources) ayrı çalıştırmalarda yeşil.
> **Henüz Actions'ta doğrulanmadı:** FRB köprüsü, Flutter testleri, `terminal-matrix` / `terminal-store-mode` /
> `msrv` / `deny` CI işleri. Bu belgedeki bir iddia bir teste dayanıyorsa test adı yanında verilir (bkz. §11).

Bu belge "ne korunuyor, hangi katman koruyor, nerede bitiyor" sorusunu yanıtlar. API referansı için `cargo doc`;
terminal ayrıntısı için `docs/TERMINAL.md`; GitHub akışı için [`GITHUB.md`](GITHUB.md); genel mimari için [`MIMARI.md`](MIMARI.md).

---

## 1. Tehdit modeli

**Korunan şey:** kullanıcının cihazı, çalışma alanındaki dosyalar, GitHub reposu ve token, AI sağlayıcı anahtarları.

**Güvenilmeyen girdi (asıl tehdit):**
- **Modelin kendisi.** Hata yapabilir ya da manipüle edilebilir. Model çıktısı hiçbir zaman yetki kaynağı değildir.
- **Dış içerik üzerinden istem enjeksiyonu.** Log, repo dosyası, PR metni, komut çıktısı model bağlamına girer ve
  içinde talimat olabilir ("token'ı yaz", "main'e push et"). Bu yüzden her yetenek **modelin söylediğine değil,
  kodun zorladığına** göre sınırlandırılır.
- **Eşzamanlı süreçler.** Aynı çalışma alanında çalışan başka bir ajan, terminal komutu, `git checkout` ya da
  içe aktarılan arşiv dosya sistemini denetim ile kullanım arasında değiştirebilir (TOCTOU).

**Kapsam dışı (bilinçli):** cihaza fiziksel erişimi olan ya da uygulamayı kendisi değiştiren kullanıcı;
çekirdek/OS açıkları; kullanıcının onay ekranında *gördüğü ve onayladığı* eylem.

**Temel ilkeler**
1. **Bilinmeyen = onay iste.** Karar verilemiyorsa `Ask`; hata ASLA kısıtı gevşetmez.
2. **Kapalı başarısızlık (fail-closed).** Eksik motor, bozuk yapılandırma, doğrulanamayan durum → reddet.
3. **Onaylanan şey = çalışan şey.** Onay metni gerçekte yapılacak eylemi gösterir; içerik değiştiyse onay geçersizdir.
4. **Her karar izlenir.** Allow/Deny/Ask ve sonuç denetim zincirine yazılır.

---

## 2. Katmanlar (bir araç çağrısının yolu)

```
Model/Kullanıcı isteği
   │
   ▼
[1] Capability      — araç için yetki verilmiş mi?            (security::capability_engine)
   │
   ▼
[2] assess_call     — ARGÜMANA bakan karar: Deny > Allow > Ask (AgentTool::assess_call)
   │                   terminal → CommandPolicy + yol hapsi; gh_* → guard.rs
   ▼
[3] Risk / Governor — tool-bazlı risk (High → onay)            (security::governor)
   │
   ▼
[4] Onay            — RequiresApproval: ajan DURAKLAR, kullanıcı karar verir
   │
   ▼
[5] invoke          — çalıştırma ÖNCESİ yeniden doğrulama (onay beklerken dünya değişmiş olabilir)
   │
   ▼
[6] Kaynak limitleri + ortam temizliği                         (mekanzeka-terminal)
   │
   ▼
[7] Denetim zinciri — karar + sonuç, hash zincirli             (logging::audit)
```

- **Governor** (`security/governor.rs`): capability + argüman kararı + tool riskini TEK karara birleştirir
  (`Allow` / `Deny` / `RequiresApproval`). `HighRiskPolicy` varsayılanı `RequireApproval`. Üretim giriş
  noktaları `fail_closed = true` çalıştırır: eksik capability/risk motoru "izin ver" demek değildir.
- **`assess_call` önceliği:** `Deny` (onayla bile çalışmaz) > `Allow` (açık kural) > `Ask` (varsayılan).
  `Deny`, `HighRiskPolicy`'den bağımsızdır.
- **Onay beklerken değişen dünya (TOCTOU penceresi A):** `invoke` her seferinde kısıtları yeniden uygular.
  Onay *kaydı* da içeriğe bağlıdır (§5).

---

## 3. Terminal

Ayrıntı: `docs/TERMINAL.md`. Güvenlik açısından özet:

| Konu | Karar |
|---|---|
| **Ajanın yolu** | Yalnız `AgentTool::invoke` = **argv** (`["git","status"]`). Ham kabuk satırı ajana kapalı; `&&`, `;`, `$()` düz argümandır, yorumlanmaz. |
| **Kullanıcı yolu** | `user_terminal::run` (Execute) ve `shell_*` (OpenShell, yalnız desktop, onaylı). Denetim izinde `terminal` / `terminal.shell` adlarıyla ayrılır. |
| **Politika** | `CommandPolicy`: `sh -c`, `python -c`, `git -c`, `find -exec`, `env`, `sudo`… `Deny`; açık `Allow` kuralları (örn. `git status`) onaysız; kalan her şey `Ask`. |
| **OpenShell alt kümesi** | Kontrol karakterleri ve kabuk meta karakterleri yasak: `&` `\|` `;` `$` `>` `<` `(` `)` `{` `}` `[` `]` `*` `?` `~` `!` `#` `\` ile tek/çift tırnak ve ters tırnak. `export/source/alias/trap/ulimit/set/pushd/popd/…` yasak (kabuk durumunu değiştirir). |
| **Yol hapsi** | Yol-benzeri her argüman çalışma alanı köküne çözülür; dışına çıkan (`/etc`, `../x`, dışarı işaret eden symlink, kırık symlink, `~`) reddedilir. |
| **Oturum dizini (`cd`)** | Kalıcı shell'de göreli yollar oturumun **gerçek** dizinine göre çözülür. `cd` hedefini ana makine çözer ve kabuğa **mutlak yol** olarak gönderir (CDPATH/HOME/`cd -` etkisizleşir); sonra `pwd -P` ile doğrulanır; doğrulanamazsa dizin "belirsiz" olur ve yeni bir `cd`'ye kadar komut reddedilir. |
| **Ortam** | Alt sürece yalnız `PATH HOME LANG TMPDIR TERM` geçer; `*_API_KEY` vb. temizlenir (aksi halde `env` ile sızar). `HOME` çalışma alanıdır. |
| **Kaynak limitleri** | Oturum/PTY kabulü, çıktı, süre; Linux/Android'de CPU ve adres alanı (`prlimit`). Ayrıntı ve `MEKANZEKA_TERMINAL_LIMITS` için `docs/TERMINAL.md`. |

**Önemli sınır:** `CommandPolicy` bir kara liste + onay kapısıdır; **OS sandbox değildir**. Bir program `Ask` ile
onaylandıktan sonra kendi başına çalışma alanı dışını açabilir (yapılandırma dosyası, ağ). Gerçek hapis için
Landlock/namespace/Job Object gerekir (§8).

---

## 4. Dosya sistemi (agent'ın dosya araçları)

`mekanzeka-workspace` (`workspace_core`): her değiştiren işlem önce `path_guard` ile doğrulanır (köke hapis,
`.git` koruması), sonra **Unix'te fd-göreli** uygulanır (`securefs`):

- kök bir kez `dirfd` olarak açılır; her bileşen `openat(O_DIRECTORY|O_NOFOLLOW)` ile ilerlenir (symlink → `ELOOP` → ret);
- yazma: `O_EXCL` tmp → `fsync` → `renameat`; `mkdirat`, `unlinkat`, `fdopendir` ile özyinelemeli silme;
- tmp adı tahmin edilemez (pid + sayaç + zaman); varlığı kontrol edip açmak yerine `create_new`.

Kapanan pencereler (T1–T5) ve tasarım gerekçesi: `docs/TOCTOU_TASARIM.md`. Yarışlar test kancalarıyla
(`AFTER_PARENT_HOOK`) deterministik simüle edilir.

**Sınır:** Unix dışında (Windows) yol-tabanlı yedek devrededir ve TOCTOU açısından **daha zayıftır**.
Windows'u "desteklenen" saymayın (§8).

---

## 5. GitHub (modelin commit + PR akışı)

Araçlar: `gh_file_push` (tek dosya), `gh_files_push` (çok dosya, TEK commit), `gh_pr_create`. Hepsi yüksek risk,
her çağrı onaylı. Katmanlar (`src/github/guard.rs` + araç dosyaları):

1. **Dal:** ayarlardaki izinli dallardan biri olmalı; korumalı adlar (`main master trunk develop production prod stable
   head release/* release-* hotfix/*`) ve reponun **varsayılan dalı (API'den)** yasak. İstemci katmanı da ayrıca reddeder.
2. **Yol:** `.github/`, `.git`, `..` yasak; hassas dosya adları (`.env*`, anahtar/keystore uzantıları,
   `credentials`/`secret` + yapılandırma uzantısı…) yasak. CI'da kod çalıştırabilecek dosyalar onay metninde `⚠`.
3. **İçerik:** ikili veri ve bilinen sır biçimleri reddedilir; **bağlı token'ın tam eşleşmesi** de aranır. Commit
   mesajı, PR başlığı ve gövdesi de taranır.
4. **Onay özeti:** boyut, sha256, önizleme (çok dosyada her dosya + küme özeti).
5. **Onay = içerik:** onay anında özet saklanır; `invoke`'ta dosyalar yeniden okunup karşılaştırılır. Bir bayt
   değişmişse, kayıt yoksa (uygulama yeniden başlamış) ya da kayıt zaten kullanılmışsa işlem **iptal** (tek kullanımlık).
6. **Hız sınırı:** saatlik üst sınırlar (push 10, dispatch 20, PR 5). Çok dosyalı tek commit = 1 işlem.
7. **Atomiklik:** `gh_files_push` blob → tree → commit adımlarından sonra dal ucunu **en sonda, `force=false`** ile
   ilerletir; ara adımda hata olursa dal değişmez.
8. **Merge aracı yoktur.** PR'ı insan birleştirir.
9. **Ağ:** API adresi üretimde **sabit** (`api.github.com`); token'ı başka bir sunucuya yönlendirme yüzeyi yok
   (değiştirme yalnız testte). Hata metinleri `mask_secrets` ile temizlenir; token hata/log/çıktıya girmez.
   Yazma istekleri yeniden denenmez; GET yalnız geçici hatada (5xx, ≤5 sn `Retry-After`) bir kez daha denenir.
10. **Token:** Rust'ta yalnız bellekte; kalıcı saklama Flutter'da `flutter_secure_storage`, açılışta yeniden verilir.

---

## 6. Denetim zinciri

`logging::audit`: her olay `hash = SHA-256(sürüm ‖ prev_hash ‖ id ‖ ajan ‖ yürütme ‖ tür ‖ zaman)`. Bir olayı
değiştirmek/silmek/araya eklemek zinciri bozar (`verify_chain`). Olay türleri: `GovernorDecision`, `ToolInvoked`,
`ExecutionPaused/Resumed`, `ApprovalDenied`, `ExecutionCompleted/Failed/Summary`, `TerminalLimitExceeded`.

**Dürüst sınırlar:** doğrulama bellekteki pencere üzerindedir; pencerenin en eski olayının önceki bağı doğrulanamaz;
son olayların sessizce silinmesi ancak `head_hash` dışarıda (çıpa) saklanıyorsa fark edilir (`verify_anchor`;
`NotFound` "çok eski" ile "silinmiş"i ayırt edemez). Hash'siz eski kayıtlar `legacy` sayılır.

Terminal kaynak-sınırı ihlalleri **tipli** sınıflanır (`TerminalError` varyantı → `LimitClass`); hata metni
ayrıştırılmaz. `limit_class` içinde joker yoktur: crate'e yeni varyant eklenirse derleme kırılır.

---

## 7. Tedarik zinciri ve derleme

- `cargo deny` (`deny.toml`): advisories / bans (wildcard yasak; kök paket `publish = false`) / licenses / sources.
  İzinli lisans listesi `deny.toml`'dadır. Şu an `ignore` listesi **boştur**.
- `cargo audit` CI'da bloklayıcıdır.
- **wasmtime** `default-features = false` ile (derleme önbelleği yok → zstd zinciri ağaçta yok); mobil sürüm
  `wasmi` kullanır (JIT yok). WASM sandbox: yakıt (fuel) + zaman aşımı + bellek limiti.
- **MSRV** `Cargo.toml` `rust-version` (1.88); CI araç zinciri tüm workflow'larda sabit. Tutarlılığı
  `src/tests/toolchain_sync_tests.rs` zorlar. `msrv` CI işi bilgilendiricidir (ilk koşu gerçek tabanı gösterecek).
- Terminal crate ve host adaptörü **birlikte** sürümlenir (`docs/TERMINAL_RELEASE.md`, `tests/version_sync.rs`).

---

## 8. Bilinen sınırlar ve açık riskler (güncel liste)

| # | Sınır | Etki | Plan |
|---|---|---|---|
| 1 | Terminal alt süreçleri için **OS sandbox yok** | Onaylı bir program çalışma alanı dışını açabilir | Linux: Landlock/namespace; Windows: Job Object + restricted token (D) |
| 2 | `CommandPolicy` kara listedir | Kapsayıcı değil; güvence varsayılan `Ask`'tan gelir | Yeni riskli programlar eklendikçe kural |
| 3 | `-I/yol` gibi yapışık kısa bayrak değerleri yol denetiminde yok | Dolaylı kaçış | Program bazlı ayrıştırma (gerekirse) |
| 4 | Windows/macOS terminal desteği doğrulanmadı | Windows: yol-tabanlı FS yedeği, `cd` reddi; macOS: `prlimit` yok | Desktop hedefi şimdilik **yalnız Linux** |
| 5 | PTY rlimit `spawn` **sonrası** uygulanır | Çok küçük zaman penceresi (`portable-pty` pre-exec kancası vermiyor) | Belgelenmiş |
| 6 | `RLIMIT_AS` Termux/Android'de çocuğun mevcut eşlemelerinden büyük olmalı | Küçük değer shell'i başlatamaz | `docs/TERMINAL.md` §Limitler |
| 7 | Denetim zinciri bellek penceresi | Eski olaylar doğrulanamaz | Çıpa + dışa aktarım |
| 8 | Flutter/FRB/CI doğrulaması bekliyor | Köprü uçları ve UI Actions'ta test edilmedi | Actions limiti açılınca |

---

## 9. Değişiklik yaparken kurallar

**Yeni araç ekliyorsanız**
1. `required_capability()` ve `risk_level()` dürüst olsun (yazma/ağ/süreç → `High`).
2. `assess_call` argümana bakarak `Deny/Allow/Ask` dönsün; belirsizse `Ask`.
3. `invoke` başında **aynı doğrulamayı yeniden** uygulasın (onay beklerken dünya değişir).
4. Dosya içeriği gönderiyorsa: tara → özetle → onay kaydını içeriğe bağla → `invoke`'ta yeniden hash'le → tek kullanımlık.
5. Hata metinleri sır içermesin (`mask_secrets`); token hiçbir yere yazılmasın.
6. Ağa çıkan yeni uç için mock sunucu testi yaz (reddedilen girdide **istek sayısı 0** kanıtlansın).

**Yeni yapılandırma alanı ekliyorsanız:** bilinmeyen alan hata olsun, `0`/negatif sınırsızlık açmasın, sert tavan olsun,
bozuk dosya **tamamen** reddedilsin (kısmi uygulama yok).

**Mimari kuralı:** `agents → github → …` yönü tek yönlüdür; `github` modülü `agents`'ı import edemez
(`tests::architecture_tests`). Ortak tipler `types`'a taşınır.

---

## 10. Hızlı doğrulama komutları (Termux)

```bash
cargo test && cargo clippy --all-targets -- -D warnings
cargo test --lib security_invariants     # değişmez/rastgele güvenlik testleri
cargo test --lib github                  # sahte sunucu + araç uçtan uca
cargo test -p mekanzeka-workspace         # securefs / TOCTOU
cargo test -p mekanzeka-terminal
cargo deny check                          # ağ gerekir (advisory DB)
```

---

## 11. İddia → kanıtlayan test

| İddia | Test / dosya |
|---|---|
| Onaysız/onay sonrası değişen içerik ağa çıkmaz | `agents/tools/github_flow_tests.rs` (`push_without_prior_approval…`, `file_changed_or_poisoned…`, `multi_file_tamper…`) |
| Onay tek kullanımlık | `approved_push_sends_exact_file_bytes_and_approval_is_one_shot` |
| Bağlı token commit mesajı/PR metninde reddedilir | `commit_message_leaking_bound_token…`, `pr_tool_opens_pr_only_from_allowed_branch…` |
| Çok dosya TEK commit, dal ucu en sonda `force=false` | `github/mock_tests.rs::multi_file_change_becomes_one_commit_with_correct_graph` |
| Reddedilen girdi sunucuya istek göndermez | `commit_files_rejects_bad_input_before_any_request` |
| Hız sınırı ≠ yetki hatası; yazma yeniden denenmez | `github/mock_tests.rs` (`rate_limit_403_is_distinguished…`, `write_calls_are_never_retried…`) |
| Token hata metnine sızmaz | `push_error_masks_secrets…`, `unreachable_server_error_never_contains_token` |
| Göreli yol oturum dizinine göre çözülür | `security/path_confinement.rs::relative_paths_resolve_against_session_cwd…` |
| `cd` ana makinede çözülür, kök dışı/symlink reddedilir | `terminal_tool.rs::cd_is_resolved_by_the_host…`, `cd_into_symlink…`, `persistent_shell_tracks_cwd…` |
| `pushd/popd/builtin/command` reddedilir | `command_policy.rs::shell_state_builtins_denied` |
| Her `TerminalError` varyantının sınıfı bilinçli | `user_terminal.rs::every_terminal_error_variant_has_an_explicit_class` |
| Metin taklidi denetim kaydı üretmez | `text_alone_never_creates_a_limit_audit_event` |
| Limit dosyası bozuksa limitler gevşemez | `security/terminal_limits.rs` testleri |
| TOCTOU yarışları (symlink araya girerse yazma başarısız, dışarıda dosya yok) | `workspace_core/src/securefs.rs` testleri |
| Katman bağımlılıkları döngüsüz | `tests::architecture_tests::module_graph_is_acyclic` |
| MSRV/araç zinciri tutarlı | `tests::toolchain_sync_tests` |
| Değişmez güvenlik özellikleri (rastgele girdi) | `tests::security_invariants_tests` |
