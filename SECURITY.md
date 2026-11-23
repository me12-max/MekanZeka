# Security Policy / Güvenlik Politikası

[English](#english) | [Türkçe](#türkçe)

## English

### Supported versions

MekanZeka is in **alpha** (`v0.1.x`). Only the latest release receives security fixes.

### Reporting a vulnerability

**Please do not open a public issue for security problems.** Report them privately through GitHub:

> **Security** tab → **Report a vulnerability**
> (<https://github.com/me12-max/MekanZeka/security/advisories/new>)

Please include:

- the affected version or commit, and your platform (Android version and ABI, or OS for the server);
- clear steps to reproduce, ideally with a proof of concept;
- the impact you expect (what an attacker can do);
- any logs, with secrets removed.

### What to expect

MekanZeka is maintained by one person, so the following is best effort:

- an acknowledgement within about 7 days;
- status updates while the report is being investigated;
- a fix and a published security advisory, with credit to you if you want it;
- coordinated disclosure: please give us up to 90 days before publishing details.

### In scope

- Bypassing capability, risk or approval checks so that an action runs without the required approval
- Command-policy bypass that runs a terminal command without *ask*
- Escaping the workspace (path confinement, symlink or TOCTOU races)
- Undetected tampering with the audit hash chain (within the documented limits)
- WASM sandbox escape, or bypassing fuel, timeout or memory limits
- Authentication or role-based access control bypass in the REST/WebSocket server
- Leaking secrets (API keys, tokens) into logs, backups or the audit log
- Bypassing the GitHub write guard or secret scanning

### Out of scope (known limitations)

These are documented in the README ("Known limitations") and in
[`docs/GUVENLIK_MODELI.md`](docs/GUVENLIK_MODELI.md) §8:

- there is no OS-level sandbox for terminal child processes;
- sign-in creates a local identity and is not verified by a server;
- deleting the newest audit events is only detected if the head hash is kept elsewhere;
- vulnerabilities in third-party dependencies with no impact on MekanZeka (please report those upstream).

### Safe harbour

Good-faith security research is welcome. Please do not access other people's data, degrade services you do not own, or
publish details before a fix is available.

## Türkçe

### Desteklenen sürümler

MekanZeka **alfa** aşamasındadır (`v0.1.x`). Yalnızca en son sürüm güvenlik düzeltmesi alır.

### Zafiyet bildirme

**Güvenlik sorunları için herkese açık issue açmayın.** GitHub üzerinden gizli olarak bildirin:

> **Security** sekmesi → **Report a vulnerability**
> (<https://github.com/me12-max/MekanZeka/security/advisories/new>)

Lütfen şunları ekleyin:

- etkilenen sürüm veya commit ve platformunuz (Android sürümü ve ABI, ya da sunucu için işletim sistemi);
- yeniden üretme adımları, mümkünse bir kanıt (PoC);
- beklediğiniz etki (saldırgan ne yapabilir);
- sırları (anahtar, token) çıkarılmış loglar.

### Ne bekleyebilirsiniz

MekanZeka'yı tek kişi geliştirir, bu yüzden aşağıdakiler en iyi çaba esasıdır:

- yaklaşık 7 gün içinde alındı bilgisi;
- inceleme sürerken durum güncellemeleri;
- düzeltme ve yayımlanmış bir güvenlik duyurusu; isterseniz adınız anılır;
- koordineli ifşa: ayrıntıları yayımlamadan önce 90 güne kadar süre tanımanızı rica ederiz.

### Kapsam içi

- Yetenek (capability), risk veya onay kontrollerini aşarak gerekli onay olmadan eylem çalıştırma
- Komut politikasını aşıp terminal komutunu *sor* adımı olmadan çalıştırma
- Çalışma alanından kaçış (yol hapsi, sembolik bağ veya TOCTOU yarışları)
- Denetim hash zincirinde fark edilmeyen değişiklik (belgelenen sınırlar dahilinde)
- WASM sandbox'tan kaçış veya yakıt, zaman aşımı, bellek limitlerinin aşılması
- REST/WebSocket sunucusunda kimlik doğrulama veya rol tabanlı erişim denetimi atlatma
- Sırların (API anahtarı, token) log, yedek veya denetim kaydına sızması
- GitHub yazma korumasının veya sır taramasının atlatılması

### Kapsam dışı (bilinen sınırlar)

README'deki "Bilinen sınırlar" bölümünde ve [`docs/GUVENLIK_MODELI.md`](docs/GUVENLIK_MODELI.md) §8'de belgelenmiştir:

- terminal alt süreçleri için işletim sistemi düzeyinde sandbox yoktur;
- giriş yerel bir kimlik oluşturur, sunucu tarafından doğrulanmaz;
- en yeni denetim olaylarının silinmesi ancak baş hash dışarıda saklanırsa fark edilir;
- MekanZeka'yı etkilemeyen üçüncü taraf bağımlılık zafiyetleri (lütfen yukarı akışa bildirin).

### Güvenli liman

İyi niyetli güvenlik araştırması memnuniyetle karşılanır. Lütfen başkalarının verilerine erişmeyin, size ait olmayan hizmetleri
aksatmayın ve düzeltme çıkmadan ayrıntıları yayımlamayın.
