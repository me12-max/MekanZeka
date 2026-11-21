# Dokümantasyon dizini

Rust tarafı için belgeler. Her belgenin başında **doğrulama durumu** yazar; "Actions'ta bekliyor" denen
şeyler henüz CI'da kanıtlanmamıştır.

| Belge | Ne anlatır | Durum |
|---|---|---|
| [`MIMARI.md`](MIMARI.md) | Rust mimarisi: dağıtım biçimleri, modül haritası, katman kuralları, araç çağrısı yolu, mimari borçlar | güncel (2026-11-03) |
| [`GUVENLIK_MODELI.md`](GUVENLIK_MODELI.md) | Tehdit modeli, katmanlar, GitHub/terminal/dosya sistemi güvenliği, bilinen sınırlar, iddia → test tablosu | güncel (2026-11-01) |
| [`TERMINAL.md`](TERMINAL.md) | `mekanzeka-terminal` + host entegrasyonu: kipler, Execute/OpenShell, politika, yol hapsi, `cd` takibi, limitler, audit, köprü uçları | güncel (2026-11-01) |
| [`GITHUB.md`](GITHUB.md) | Ajanın commit/PR akışı, guard kuralları, token yaşam döngüsü | taslak (2026-11-02, kaynaktan; uçtan uca doğrulanmadı) |
| [`GELISTIRME_VE_CI.md`](GELISTIRME_VE_CI.md) | Doğrulama komutları, test katmanları, CI işleri, MSRV, sürüm ritüeli | taslak (2026-11-02, komutlar çalıştırılmadı) |
| [`PERFORMANS.md`](PERFORMANS.md) | Criterion taban çizgisi (ilk Actions ölçümü), okuma kuralları, eylemler | ilk ölçüm (2026-11-02) |
| [`SURUM_DONDURMA.md`](SURUM_DONDURMA.md) | Dondurma politikası, kapılar (G1–G10), süreç; `scripts/freeze_check.sh` | **dondurulmadı** (2026-11-03) |
| [`TERMINAL_RELEASE.md`](TERMINAL_RELEASE.md) | Crate + adaptör için tek release notu | güncel |
| [`TOCTOU_TASARIM.md`](TOCTOU_TASARIM.md) | Workspace yazma yolu: yarış pencereleri ve fd-göreli çözüm | Faz 1–3 uygulandı |
| [`IS_LISTESI.md`](IS_LISTESI.md) | Kalıcı iş listesi (açık işler) | elle tutulur |
| [`ROADMAP.md`](ROADMAP.md), [`FAZ_PLANI.md`](FAZ_PLANI.md), [`LSP.md`](LSP.md) | Eski plan/yol haritası notları | — |
| `arsiv/` | Geçerliliğini yitirmiş geçmiş notlar (yalnız tarihsel) | arşiv |

Okuma sırası (yeni katılan biri için): `MIMARI.md` → `GUVENLIK_MODELI.md` → `TERMINAL.md` → `TOCTOU_TASARIM.md`; geliştirme için `GELISTIRME_VE_CI.md`.
Sürüm geçmişi: kökteki [`CHANGELOG.md`](../CHANGELOG.md).

**Belgeleri güncel tutma kuralı:** bir davranışı değiştiren her PR, ilgili belgenin "iddia → test" satırını ya da
ilgili bölümünü de günceller. Sayısal değerleri (limit varsayılanları, sürümler) belgeye kopyalamak yerine koda/`cargo doc`'a
yönlendirin; kopyalıyorsanız doğrulama tarihini yazın.
