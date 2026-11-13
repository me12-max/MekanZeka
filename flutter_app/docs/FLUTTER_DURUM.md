# AetherOS Flutter — Durum ve Açık İşler

Son güncelleme: 2026-10-21. Önceki üç inceleme belgesinin (FLUTTER_REVIEW, FLUTTER_PRO_REVIEW,
PROFESSIONALIZATION_CHANGELOG) birleşik ve güncel hâlidir.

> **Doğrulama notu.** Bu değişiklikler Flutter/Dart SDK'sı olmayan bir ortamda yapıldı: `flutter analyze`,
> `flutter test` ve APK derlemesi çalıştırılamadı. Yapılan statik kontroller: tüm import/part yolları dosya
> sistemine karşı çözümlendi, parantez dengesi denetlendi, `cargo fmt --check` (Rust) geçti. Kesin doğrulama
> CI'dadır (`.github/workflows/build_apk.yml` → `codegen` job'u: analyze + test + size guard + coverage).

## Tamamlananlar

| Alan | Durum |
|---|---|
| Rust köprü sınırı (`AetherApi` → servisler), mimari testi | Tamam |
| Lifecycle-aware polling (`LifecyclePoller`), arka planda yeniden kurulma hatası düzeltildi | Tamam + test |
| Workflow retry kalıcılığı + JSON doğrulama, Script Editor save/derle ayrımı | Tamam |
| WASM yedek/geri yükleme (`.aetheros` ZIP v2), boyut/giriş/açılmış boyut sınırları | Tamam + test |
| AI sağlayıcıları: güvenli anahtar saklama, runtime model keşfi, açılışta hata bildirimi | Tamam + test |
| **Görev iptali** (Rust `cancel_task` + Dart + arayüz) | Tamam + test |
| **Terminal onay kapısı** (diyalog / tek kullanımlık `confirm`) | Tamam + test |
| **WASM → agent aracı** (ek olarak `.wasm`, modül ekranından kayıt, `wasm_execution`) | Tamam + test |
| Açık temada okunamayan sabit beyaz metinler (`Colors.white*`) | Tamam |
| Rust `TaskState` ↔ Dart eşlemesi (`Persisted`, `Scheduled` eksikti) | Tamam + test |
| Kullanılmayan bağımlılıklar (`gap`, `intl`, `cupertino_icons`, `riverpod`) | Silindi |
| Release imza altyapısı (`key.properties`, CI secret'ları) | Tamam (secret'lar sizde) |

## Açık işler

1. **Release imzası:** GitHub secret'ları `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD`, `KEY_ALIAS`
   tanımlanmalı. Tanımsızsa APK debug anahtarıyla imzalanır (CI uyarı verir).
2. **`pubspec.lock` ↔ CI Flutter sürümü:** kilit dosyası Flutter ≥3.38.4 / Dart ≥3.10.3 ile üretilmiş, CI 3.24.5
   kullanıyor. Ya kilit CI SDK'sıyla yeniden üretilmeli ya da Flutter + Android araçları (AGP/Gradle/Kotlin) birlikte
   yükseltilmeli.
3. **Yerelleştirme:** delegate'ler bağlı, metinler Türkçe sabit. ARB'ye taşıma ayrı bir iştir (Flutter sürümüne bağlı
   üretim ayarı gerektirir).
4. **Cihaz smoke testi:** WASM yükle → agent'a ekle → araç çağrısı → onay; görev gönder → iptal; AI sağlayıcı
   kaydet → yeniden başlat → sohbet; yedekle → geri yükle.
5. **Rust CI yamaları:** `build_apk.yml` derleme sırasında `memory.rs` ve `lib.rs`'i yamalıyor; kaynağa işlenmeli.
6. **Script aracı argümanları:** `ScriptTool::invoke` argümanları yok sayar (giriş noktası argümansız çalışır);
   parametre alan WASM'lar için Rust tarafında argüman aktarımı gerekir.
7. **Sabit ikincil renkler:** `AetherAdaptive` geçici köprüdür; ekranlar zamanla `AetherThemeTokens`'a taşınmalı.
8. **Kısmen testli alanlar:** `frb_*` servisleri (köprüye bağlı), feature ekranları için widget testleri.
