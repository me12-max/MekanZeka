# Yoza — Faz 1 / Adım 5a (feature-first iskelet + katman kuralları)

Uygulama: zip'i aç, repo kökünden `bash yoza_faz1_adim5a_patch/apply.sh .` çalıştır
(dosyaları kopyalar, taşınan/silinen eski dosyaları kaldırır). Ardından
`cd flutter_app && flutter analyze && flutter test`.

Not: Bu ortamda Flutter yok. Doğrulama: taşıma sonrası `lib/`, `test/` içindeki TÜM import/export/part
yolları dosya sistemine karşı çözümlendi (çözülemeyen yok), 28 import yeniden yazıldı, katman kuralları
Python ile aynı mantıkla denetlendi (0 ihlal). Derleme CI'da doğrulanacak.

## Taşınanlar
| Eski | Yeni |
|---|---|
| `services/ai_model.dart`, `ai_model_catalog.dart`, `ai_provider_service.dart` | `features/ai_providers/data/` |
| `screens/ai_settings_screen.dart` | `features/ai_providers/presentation/` |
| `services/workflow_validator.dart` | `features/workflows/domain/` |
| `core/app_theme.dart` | `ui/design/legacy_app_theme.dart` |

Etki: `core/` artık arayüze bağımlı değil; `ui/views/settings` artık `screens/` yerine feature'ı import ediyor;
`lib/services/` kalktı. 11 eski ekran + 2 test import yolları güncellendi.

## Silinenler (hiçbir yerden import edilmiyordu)
`application/architecture.dart`, `commands/command_architecture.dart`, `navigation/navigation_architecture.dart`,
`state/state_architecture.dart` (yalnızca sabit içeren P0 sözleşme taslakları), `navigation/sidebar_view.dart`
(boş soyut sınıf). İçerikleri artık `ARCHITECTURE.md` ve testte.

## Yeni
- `ARCHITECTURE.md`: katmanlar, kurallar, taşıma planı.
- `test/architecture_test.dart`: 14 bağımlılık kuralı + "kurallar boşa geçmesin" kontrolü. Yeni bir ihlalde CI kırılır.

## Editör: Kaydet düğmesi (telefonda Ctrl+S yok)
Aktif sekme değişmişse sekme şeridinin sağında "Kaydet" ikonu görünür; kaydedince nokta ve ikon kaybolur.
