# AetherOS Faz 6 — Kalite kontrol listesi

Tarih: 2026-10-19 · Mimari faz 1–5 sonrası kalite kapısı.

## Tema & token

- [x] Light varsayılan: canvas `#F5F7FA`, accent `#6558D3` (`AetherColorPrimitives.lightCanvas` / `accentLight`)
- [x] Shell (activity / title / status / sidebars) token kullanıyor (`AetherThemeTokens`)
- [x] Explorer / Diff / SCM / Terminal / Search token + git light renkleri
- [x] Agent paneli sekmeli (Sohbet / Plan / Dosyalar / Onay) — `agent_panel` `_AgentTab`
- [x] Görev merkezi filtreleri + empty/loading/error (`TaskListScreen` + state views)
- [x] Settings: AI bölümü operasyondan ayrı (`SettingsView` section headers)
- [x] Audit / SubmitTask / Backup light uyumlu (theme tokens; legacy `AetherColors` kaldırıldı)

## Etkileşim & erişilebilirlik

- [x] `AetherInteraction.resolveFor` light wash kullanıyor
- [x] Durum asla yalnızca renkle değil: ikon + metin (git, task, agent, audit)
- [x] `AccessibilityHost` MediaQuery (reduced motion / contrast) bağlı
- [x] Focus ring light/dark (`AetherBorders.focus` / `focusLight`)

## Responsive

- [x] `<600` mobile nav; `≥600` activity bar (`responsive_shell_test`)
- [x] Breakpoints: 600 / 900 / 1200

## Mimari kalite (faz 1–5 borcu)

- [x] UI katmanı `AetherApi` import etmez (`architecture_test`)
- [x] `ServiceScope` + domain servisleri
- [x] `RuntimeGateway` / `kUseWorkbench` / `/legacy` yok
- [x] God-file CI guard (`tool/check_file_sizes.sh`)
- [x] Workbench `legacy_app_theme` import etmez

## Testler

```bash
flutter test test/theme_tokens_test.dart
flutter test test/git_colors_test.dart
flutter test test/interaction_resolve_test.dart
flutter test test/responsive_shell_test.dart
flutter test test/settings_chrome_test.dart
flutter test test/architecture_test.dart
flutter analyze --no-fatal-infos --no-fatal-warnings
```

## Kabul

- [ ] Analyze hedefi: **error = 0** — CI `codegen` job'unda doğrulanır (yerelde çalıştırılmadı)
- [x] Kritik widget / mimari testleri tanımlı
- [x] Light tema varsayılan (`ThemeMode.light` in `main.dart`)
- [ ] Fiziksel cihaz smoke (manuel; CI debug APK artifact)

## Bilinen yumuşak borç

- `ai_settings_provider_card.dart` ~569 satır (form state’e bağlı; sonraki parçalama)
- Feature ekranlarında düğme içi küçük `CircularProgressIndicator` (inline busy; `AetherLoadingView` tam sayfa için)
- Feature metin renkleri: sabit beyazlar kaldırıldı (miras alınan tema rengi + `AetherAdaptive`); kademeli `AetherThemeTokens`'a taşınacak

## Sonuç

Faz 6 kalite kapısı **kod + test iskeleti** açısından kapatıldı.
Cihaz smoke ve provider_card parçalama sonraki iterasyon.

Güncel durum ve açık işler: `docs/FLUTTER_DURUM.md`.
