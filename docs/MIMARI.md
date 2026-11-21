# Mimari (Rust tarafı)

**Doğrulama durumu (2026-11-03):** Bu belge kaynak ağacından (`src/`, `Cargo.toml`, `src/tests/architecture_tests.rs`)
çıkarılmıştır. Satır sayıları yaklaşıktır ve sürümle değişir; kesin değerler için `tokei`/`wc` kullanın.
Güvenlik ayrıntısı → [`GUVENLIK_MODELI.md`](GUVENLIK_MODELI.md); terminal → [`TERMINAL.md`](TERMINAL.md).

## 1. Amaç ve konumlandırma

MekanZeka, **denetlenebilir ve yönetilen (governed) bir agent çalışma zamanıdır**. Ayırt edici özellik, her araç çağrısının
sabit bir hattan geçmesidir: **yetenek (capability) → risk → onay → denetim kaydı (audit)**. Model çıktısı hiçbir zaman
yetki kaynağı değildir; sınırları kod zorlar (bkz. `GUVENLIK_MODELI.md` §1). Genel amaçlı dağıtık orkestrasyon kapsam dışıdır
(`ROADMAP.md`).

## 2. Dağıtım biçimleri

| Biçim | Giriş noktası | Not |
|---|---|---|
| Sunucu ikilisi | `src/main.rs` → `mekanzeka` | REST + WebSocket (`src/api`), ortam değişkenleriyle yapılandırılır (`MEKANZEKA_*`) |
| Mobil/masaüstü kütüphane | `crate-type = ["cdylib","staticlib","rlib"]` | Flutter, `flutter_rust_bridge` ile `src/bridge/api/*` uçlarını çağırır |
| Yardımcı crate'ler | `mekanzeka-terminal`, `mekanzeka-intent`, `workspace_core` (`mekanzeka-workspace`) | Kök `[workspace]` üyesi; ayrı sürümlenir |

WASM yürütme arka ucu derleme zamanında seçilir (`Cargo.toml [features]`):
`backend-wasmtime` (JIT; sunucu/masaüstü varsayılanı) ve `backend-wasmi` (yorumlayıcı; Android/Play Store için zorunlu).
Her iki arka uç da CI'da test edilir (`test`, `test-wasmi`).

## 3. Modül haritası

| Modül | Sorumluluk |
|---|---|
| `types`, `errors` | Temel katman: kimlikler, zaman damgaları, `AgentTool` sözleşmesi, hata türleri. **Başka iç modüle bağlanmaz.** |
| `events`, `metrics`, `logging` | Olay veri yolu (`EventBus`), çalışma zamanı metrikleri, telemetri/log dışa aktarımı |
| `task`, `worker`, `runtime` | Görev tanımı/öncelik/yeniden deneme, 4 kademeli öncelik kuyruğu, işçi havuzu, zamanlayıcı, geri basınç, bootstrap/kapanış |
| `wasm` | WASM modül deposu ve yürütme (wasmtime/wasmi), sandbox limitleri |
| `persistence` | Kalıcı kayıt motoru, anlık görüntü, kurtarma, şifreleme |
| `security` | Yetenek motoru, risk motoru, Governor, komut politikası, **yol hapsi** (`path_confinement`), audit zinciri, RBAC, terminal limitleri |
| `agents` | Governance (onay, bütçe, iptal, yaşam döngüsü), planlama, bellek, çoklu agent, **araçlar** (`agents/tools`: workspace, terminal, GitHub, görev, log, uzak/cluster, wasm kaydı), çalışma döngüsü |
| `ai` | Sağlayıcılar (Anthropic, OpenAI, Gemini, Ollama), yönlendirici, çıkarım istek/yanıtı |
| `workflows`, `orchestration` | DSL → grafik derleme, yürütücü, checkpoint; durum makinesi, koordinasyon. `workflows/agent_tool.rs` agent'a `workflow_*` araçlarını sunar |
| `remote` | Cluster durumu, düğüm keşfi, heartbeat, HTTP taşıma (`MEKANZEKA_CLUSTER_TOKEN`) |
| `github` | REST istemcisi, **yazma koruma katmanı** (`guard.rs`), sır taraması, hız sınırları |
| `scripting` | Betik motoru ve betik araçları |
| `api` | REST/WebSocket adaptörü (en üst katman) |
| `bridge` | Flutter FFI adaptörü (`bridge/api/*`); `frb_generated.rs` kod üretimidir |

## 4. Katman kuralları (testle zorlanır)

`src/tests/architecture_tests.rs` üretim kodunun `crate::…` bağımlılık grafiğini kaynaktan çıkarır ve denetler:

1. Graf **döngüsüzdür**.
2. `types` ve `errors` başka hiçbir iç modüle bağlanmaz.
3. `bridge` hiçbir modül tarafından import edilmez; `api` yalnız `bridge` tarafından kullanılabilir.

Pratik sonuçlar: ortak tipler en alt katmanda tanımlanır (örn. `WorkflowEntry` `workflows` altında, `bridge` onu yeniden
dışa açar); yeni bir modül bağımlılığı eklemeden önce testin geçtiğini doğrulayın.

## 5. Bir araç çağrısının yolu

```
Model çıktısı ─▶ AgentTool.assess_call ─▶ CapabilityEngine ─▶ RiskEngine ─▶ Governor
                  (Allow/Ask/Deny)         (yetenek var mı?)   (risk düzeyi)   (politika + onay)
                                                                                    │
                       onay diyaloğu (Flutter) ◀── Ask ─────────────────────────────┘
                                                                                    ▼
                                         AgentTool.invoke ─▶ guard/yol hapsi ─▶ yan etki ─▶ Audit zinciri
```

- Her araç `required_capability()` ve `risk_level()` bildirir; listede olmak izin vermez.
- Kayıt noktası: `bridge/api/task.rs::append_task_tools` (görev, log, GitHub, uzak, workflow araçları) ve `append_workspace_tools`.
- Ayrıntılı katman anlatımı ve iddia → test tablosu: `GUVENLIK_MODELI.md` §2, §11.

## 6. Kalıcılık ve durum

- Kalıcı kayıtlar `persistence` motorundadır; agent ve workflow kayıtları bellekte tutulup açılışta/yazımda kalıcıya aktarılır.
- Bridge, süreç başına tek `MobileRuntime` tutar (`OnceLock`); `ROADMAP.md` Faz 2 bunu enjekte edilen bir bağlama taşımayı hedefler.
- GitHub token'ı yalnız bellekte; kalıcı saklama Flutter tarafında `flutter_secure_storage` (bkz. `GITHUB.md` §4).

## 7. Bilinen mimari borçlar

- Global `OnceLock<MobileRuntime>` (test izolasyonunu zorlaştırır).
- `ai/{memory,planner,tools,context}` ile `agents/*` arasındaki kavramsal örtüşme (`ROADMAP.md` Faz 1).
- Bağlanmış ama henüz uçtan uca denenmemiş araçlar: `remote_execute_task` (yalnızca teslim garantisi verir, uzak tamamlanma doğrulanmaz), `workflow_*`.
- Bazı alanlar bilinçli olarak okunmuyor (`#[allow(dead_code)]`: wasmi `fuel_limit`/`engine`, `set_high_risk_policy`); her biri kod yorumunda gerekçelidir.
