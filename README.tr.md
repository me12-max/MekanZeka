# MekanZeka

**Telefonunuz için denetlenebilir AI kodlama agent'ı: yönetilen araç hattı, WASM sandbox çalışma zamanı ve kurcalamaya dayanıklı denetim kaydı.**

[![CI](https://github.com/me12-max/MekanZeka/actions/workflows/ci.yml/badge.svg)](https://github.com/me12-max/MekanZeka/actions/workflows/ci.yml)
[![Android APK](https://github.com/me12-max/MekanZeka/actions/workflows/build_apk.yml/badge.svg)](https://github.com/me12-max/MekanZeka/actions/workflows/build_apk.yml)
[![Lisans: Apache-2.0](https://img.shields.io/badge/lisans-Apache--2.0-blue.svg)](LICENSE)
![Durum: alfa](https://img.shields.io/badge/durum-alfa-orange.svg)

[English](README.md) | Türkçe

> **Durum: v0.1, erken önizleme (alfa).** MekanZeka aktif geliştirme aşamasındadır ve üretim ortamı için sertleştirilmemiştir.
> Önemli işlerde güvenmeden önce [Bilinen sınırlar](#bilinen-sınırlar) bölümünü okuyun.

## MekanZeka nedir?

MekanZeka, **yönetilen (governed) bir agent çalışma zamanı** ile **önce Android'e odaklanan bir Flutter uygulamasıdır**. Yapay zekâ
modeli eylem önerir; kararı kod verir. Her araç çağrısı sabit bir hattan geçer: **yetenek (capability) → risk → onay → denetim
kaydı (audit)**. Model çıktısı hiçbir zaman yetki kaynağı değildir.

- **Rust çekirdek:** görev kuyruğu ve işçi havuzu, WASM sandbox, kalıcılık, güvenlik motoru, AI sağlayıcıları, GitHub istemcisi,
  REST/WebSocket sunucusu ve mobil uygulama için `flutter_rust_bridge` adaptörü.
- **Flutter uygulaması:** çalışma alanı gezgini ve kod editörü, plan ve onaylı agent sohbeti, denetim görüntüleyici, ayarlar.

## Ekran görüntüleri

<table>
  <tr>
    <td align="center"><img src="docs/images/login.jpg" width="220" alt="Giriş ekranı"><br><sub>Giriş yap veya misafir devam et</sub></td>
    <td align="center"><img src="docs/images/editor.jpg" width="220" alt="Çalışma alanı kod editörü"><br><sub>Çalışma alanı ve kod editörü</sub></td>
    <td align="center"><img src="docs/images/agent-chat.jpg" width="220" alt="Agent sohbeti"><br><sub>CI loglarını okuyan agent sohbeti</sub></td>
    <td align="center"><img src="docs/images/approval.jpg" width="220" alt="Yüksek riskli onay"><br><sub>Yüksek riskli eylem onay bekler</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/capabilities.jpg" width="220" alt="Oturum başına yetenekler"><br><sub>Oturum başına yetenekler</sub></td>
    <td align="center"><img src="docs/images/audit.jpg" width="220" alt="Zincir doğrulamalı denetim kaydı"><br><sub>Hash zincirli, doğrulanabilir denetim kaydı</sub></td>
    <td align="center"><img src="docs/images/settings.jpg" width="220" alt="Ayarlar"><br><sub>AI sağlayıcıları, GitHub, denetim, yedek</sub></td>
    <td align="center"><img src="docs/images/permission.jpg" width="220" alt="Yetki kapalı iletişim kutusu"><br><sub>Kapalı yetki: sorar, asla atlamaz</sub></td>
  </tr>
</table>

## Özellikler

- **Yönetilen araç çağrıları.** Her araç gereken yeteneği ve risk düzeyini bildirir. Bilinmeyen durumda *onay istenir*; hata hiçbir
  zaman kısıtı gevşetmez (kapalı başarısızlık). Yüksek riskli eylemler siz onaylayana kadar agent'ı durdurur.
- **Kurcalamaya dayanıklı denetim.** Her karar ve sonuç SHA-256 hash zincirine yazılır; zinciri uygulamada doğrulayabilirsiniz.
- **Güvenli çalışma alanı.** Dosya araçları çalışma alanına hapsedilir (yol hapsi, TOCTOU'ya duyarlı yazma).
- **Korumalı terminal.** Komut politikası (izin ver / sor / reddet), kaynak limitleri ve ortam temizliği.
- **GitHub entegrasyonu.** Yazma koruması, sır taraması ve hız sınırlarıyla commit ve PR akışı; agent Actions loglarını okuyabilir.
- **WASM sandbox.** Modüller yakıt (fuel), zaman aşımı ve bellek limitiyle çalışır. Sunucu ve masaüstünde `wasmtime`, Android'de `wasmi`.
- **AI sağlayıcıları.** Anthropic, OpenAI, Gemini, Ollama ve OpenAI uyumlu uç noktalar. API anahtarları cihazda saklanır ve yedeğe girmez.
- **Sunucu kipi.** API anahtarı ve JWT kimlik doğrulaması, rol tabanlı erişim denetimiyle REST + WebSocket API; Docker imajı dahil.
- **SDK'lar.** Python (`sdk/python`) ve TypeScript (`sdk/typescript`).

## Bir araç çağrısı nasıl yönetilir

```
Model çıktısı ─▶ assess_call (Deny > Allow > Ask) ─▶ Capability ─▶ Risk ─▶ Governor
                                                                             │
        uygulamadaki onay penceresi ◀──────────── Ask ───────────────────────┘
                   │ onaylandı
                   ▼
   invoke: yeniden doğrula ─▶ yol hapsi / korumalar ─▶ yan etki ─▶ denetim zinciri
```

Ayrıntılar: [`docs/MIMARI.md`](docs/MIMARI.md) (mimari) ve [`docs/GUVENLIK_MODELI.md`](docs/GUVENLIK_MODELI.md) (tehdit modeli).

## Android uygulamasını edinin

APK'yı **[Releases](https://github.com/me12-max/MekanZeka/releases)** sayfasından indirin. Her sürüm aynı anahtarla imzalanır ve
bir `SHA256SUMS` dosyasıyla gelir; bu yüzden yeni sürüm öncekinin üzerine kurulur.

- Telefonunuza uygun APK'yı seçin: çoğu güncel telefon için **arm64-v8a**, eski 32 bit cihazlar için `armeabi-v7a`.
- İsteğe bağlı: indirmeyi `sha256sum -c SHA256SUMS` ile doğrulayın.
- Tarayıcınız veya dosya yöneticiniz için "bilinmeyen kaynaklardan yükleme" iznini açın, sonra APK'yı açın.
- **Misafir modu** kutudan çıktığı gibi çalışır. Google ve GitHub ile giriş CI derlemelerinde kapalıdır: derleme bayrağı ister
  (`GOOGLE_SIGNIN_ENABLED=true` ve `com.mekanzeka.app` için Google Cloud OAuth istemcisi; `GITHUB_OAUTH_CLIENT_ID`). Giriş
  yalnızca yerel bir kimlik oluşturur; bkz. [Bilinen sınırlar](#bilinen-sınırlar).

## Sunucuyu çalıştırın

Gereksinim: Rust 1.88 veya üzeri.

```bash
export MEKANZEKA_API_KEYS="$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
cargo run --release                        # varsayılan arka uç: wasmtime
curl http://localhost:8080/health
```

Android/Termux'ta yorumlayıcı arka ucunu kullanın:
`cargo build --release --no-default-features --features backend-wasmi`.

| Değişken | Amaç |
|---|---|
| `MEKANZEKA_ADDR` | Dinleme adresi (varsayılan `0.0.0.0:8080`) |
| `MEKANZEKA_DB_PATH` | Kalıcılık dosyası |
| `MEKANZEKA_API_KEYS` | Kabul edilen API anahtarları, `X-Api-Key` başlığıyla gönderilir |
| `MEKANZEKA_API_KEY_ROLE` | API anahtarlı isteklerin rolü (geçersiz değer en az yetkili role düşer) |
| `MEKANZEKA_ADMIN_KEY`, `MEKANZEKA_JWT_SECRET` | `POST /auth/token` ile token üretimi (sonra `Authorization: Bearer`) |
| `MEKANZEKA_WORKERS`, `MEKANZEKA_MAX_CONCURRENT` | İşçi havuzu boyutu ve eşzamanlılık sınırı |

Uç noktalar: `/health`, `/metrics`, `/dashboard`, `/tasks`, `/tasks/{id}`, `/tasks/{id}/cancel`, `/modules`, `/modules/{hash}`,
`/scripts`, `/agents`, `/workflows`, `/cluster/*`, `/auth/token`, `/ws`.

Docker: `docker compose up --build` ([`docker-compose.yml`](docker-compose.yml) dosyasına bakın).

## Geliştirme

```bash
cargo fmt --all -- --check
cargo clippy --all-targets -- -D warnings
cargo test --all-targets                                   # backend-wasmtime
cargo test --no-default-features --features backend-wasmi  # Android'e giden arka uç

cd flutter_app && flutter pub get && flutter analyze lib && flutter test
```

CI, Flutter 3.47.8 ve NDK 27 kullanır. Ayrıntı: [`docs/GELISTIRME_VE_CI.md`](docs/GELISTIRME_VE_CI.md).
Uçtan uca yük testi: `bash scripts/stress_run.sh` (tek kullanımlık anahtarlarla kendi sunucusunu başlatır).

## Performans

Sayılar, zaman içindeki değişimi izlemek için bir taban çizgisidir; kapasite iddiası değildir.

**Criterion mikro ölçümleri** (GitHub-hosted runner, 2026-11-02, [`docs/PERFORMANS.md`](docs/PERFORMANS.md)):

| Ölçüm | Orta değer |
|---|---|
| Görev kuyruğu, 1 görev push + pop | 329 ns |
| Görev kuyruğu, 1000 görev | 284,9 µs |
| `scheduler/submit_100` | 12,9 µs (görev başına yaklaşık 129 ns) |
| Geri basınç acquire/release, çekişmesiz | 32,1 ns |

**Uçtan uca stres testi:** Android telefon (Termux, release derleme, `backend-wasmi`), `scripts/stress_run.sh`:

| Kontrol | Sonuç |
|---|---|
| Görev gönderim gecikmesi, 200 ardışık istek | p50 85 ms, p95 94 ms, p99 98 ms |
| Gönderim hızı, 100'lük gruplarla 1000 görev | yaklaşık 51 görev/sn |
| 300 eşzamanlı istek | 300 kabul, 0 ret |
| Sunucu belleği (RSS), 5 tur × 100 görev | 12,8 MB → 13,2 MB |
| Kontroller | 77 geçti, 0 kaldı, 3 isteğe bağlı uyarı |

Gecikme ve hız, API'nin görevi **kabul etme** hızını ölçer ve yük üretecinin `curl` başlatma maliyetini içerir; WASM yürütme süresi
değildir.

## Kalite

- 577 Flutter testi. Satır kapsamı toplamda %29, elle yazılmış kodda %36 (üretilmiş köprü, l10n ve freezed dosyaları ayrı raporlanır).
- CI; `rustfmt`, `clippy -D warnings`, iki WASM arka ucunda testler, `cargo audit` ve `cargo deny` çalıştırır.

## Bilinen sınırlar

- Terminal alt süreçleri için **işletim sistemi düzeyinde sandbox yoktur**. Koruma onay ve politikadan gelir; komut politikası bir
  kara listedir, güvence varsayılan *sor* davranışından gelir.
- Giriş **yerel bir kimlik** oluşturur; sunucu tarafında doğrulama yoktur. Bir kimlik doğrulama sınırı değildir.
- Denetim zinciri bellekteki bir pencere üzerinde doğrulanır; en yeni olayların silinmesi ancak baş hash'i dışarıda saklarsanız fark
  edilir.
- Terminal desteği yalnızca Linux ve Android'de (Termux) doğrulanmıştır; Windows ve macOS doğrulanmamıştır.
- Uygulama arayüzü varsayılan olarak İngilizcedir, Türkçe seçeneği vardır (Ayarlar → Dil); uygulama içi metinlerin bir kısmı (denetim
  etiketleri, görev ve dosya ekranları) henüz yalnızca Türkçedir. `docs/` altındaki belgelerin çoğu da Türkçedir.

Tam liste: [`docs/GUVENLIK_MODELI.md`](docs/GUVENLIK_MODELI.md) §8.

## Dokümantasyon

| Belge | Konu |
|---|---|
| [`docs/MIMARI.md`](docs/MIMARI.md) | Mimari, modül haritası, katman kuralları |
| [`docs/GUVENLIK_MODELI.md`](docs/GUVENLIK_MODELI.md) | Tehdit modeli, katmanlar, bilinen sınırlar |
| [`docs/TERMINAL.md`](docs/TERMINAL.md) | Terminal kipleri, politika, limitler |
| [`docs/GITHUB.md`](docs/GITHUB.md) | Commit ve PR akışı, koruma kuralları |
| [`docs/PERFORMANS.md`](docs/PERFORMANS.md) | Benchmark taban çizgisi |
| [`CHANGELOG.md`](CHANGELOG.md) | Sürüm notları |

## Katkıda bulunma

Sorunlar (issue) ve çekme istekleri (PR) memnuniyetle karşılanır. İş akışı ve çalıştırılacak kontroller için
[`CONTRIBUTING.md`](CONTRIBUTING.md) dosyasına bakın; iyi bir ilk katkı, yalnızca Türkçe kalan arayüz metinlerini ARB dosyalarına
taşımaktır. Soru ve fikirler için [Discussions](https://github.com/me12-max/MekanZeka/discussions) açıktır. Katkılar Apache-2.0
lisansıyla verilir (lisansın 5. maddesi).

## Güvenlik

Zafiyetleri herkese açık issue yerine **gizli olarak** bildirin (Security sekmesi, "Report a vulnerability"). Ayrıntı ve kapsam:
[`SECURITY.md`](SECURITY.md).

## Lisans

[Apache Lisansı 2.0](LICENSE) ile lisanslanmıştır; bkz. [`NOTICE`](NOTICE). Apache lisansı "MekanZeka" adı veya logosu üzerinde hak
vermez (6. madde). Üçüncü taraf bağımlılıklar kendi lisanslarını korur.
