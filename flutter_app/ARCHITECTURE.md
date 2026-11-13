# AetherOS (flutter_app) — Mimari

Bu belge `test/architecture_test.dart` ile birlikte okunur: aşağıdaki bağımlılık kuralları her `flutter test`
çalıştırmasında otomatik denetlenir.

## Katmanlar (aşağıdan yukarıya)

| Katman | Klasörler | Sorumluluk |
|---|---|---|
| Üretilmiş | `src/rust/` | flutter_rust_bridge çıktısı (CI'da üretilir). `api/aetheros.dart` elle yazılmış adaptördür (int↔BigInt dönüşümleri) |
| Altyapı | `api/`, `core/` | Rust köprüsü cephesi (`AetherApi`), saf yardımcılar (hata, log, biçimleyiciler) |
| Alan / durum | `state/`, `agent/`, `editor/`, `navigation/`, `commands/` | Değişmez durum modelleri, komut/gezinme sözleşmeleri |
| Orkestrasyon | `application/` | `AetherApplication`, kalıcılık, servis arayüzleri + FRB/Stub uygulamaları, Riverpod köprüsü |
| Tasarım sistemi | `ui/design/` | Tokenlar, tema, `AetherAdaptive` (açık/koyu temada okunur nötr renkler) |
| Sunum | `ui/shell`, `ui/views`, `ui/overlays`, `ui/widgets` | Yeni Workbench arayüzü |
| Özellikler | `features/<ad>/{data,domain,presentation}` | Dikey dilimler (hedef yapı) |
| Kök | `main.dart` | Bileşim kökü: her şeyi bağlayabilen tek dosya |

## Bağımlılık kuralları (test ile zorlanır)

- `core`, `state`, `api`, `agent`, `editor`, `navigation` → `ui/`, `screens/`, `features/`, `application/` import etmez.
- `commands` → `ui/`, `screens/`, `features/` import etmez.
- `application` → widget katmanlarını (`ui/shell|views|overlays|widgets`), `screens/`, `features/` import etmez.
  *Bilinen izin:* `ui/design/` tokenları (ör. `AetherIcons`) kullanılabilir.
- `ui/design` en altta durur: `screens`, `features`, `application`, `state`, `commands` import etmez.
- `ui/shell|views|overlays` → `screens/` import etmez (eski `screens/` klasörü kaldırıldı).
- `ui/shell|views|overlays|widgets` → `api/` import etmez (Rust köprüsü yalnızca `application/services/frb_*` üzerinden).
- `features` → `ui/shell|views|overlays` import etmez; `application/application.dart` / `providers` / `persistence` import etmez.
  *İzin:* `application/service_scope.dart` ve `application/services/*` (arayüz + gateway; `frb_*` implementasyonları değil).
- `AetherApi` import'u yalnızca `api/` ve `application/services/` (Frb* / RuntimeGateway) altında serbest.

Bir kural kırılırsa import'u kaldır, kodu doğru katmana taşı; gerçekten gerekiyorsa önce bu belgeyi ve testteki
`_rules` tablosunu birlikte güncelle.

## Özellik yapısı

```
features/<ad>/
  data/          # servisler, depolar, DTO'lar (Rust/ağ/disk)
  domain/        # saf kurallar, doğrulayıcılar, modeller
  presentation/  # ekranlar ve widget'lar
```

## Özellikler (features/)

| Özellik | İçerik |
|---|---|
| `agent` | Agent oturumu, onaylar, denetim kayıtları, AI sohbeti · `domain/`: audit biçimleyici, sohbet→agent |
| `ai_providers` | Sağlayıcı/model kataloğu, anahtar saklama, ayar ekranı |
| `home` | Eski ana ekran (tüm özelliklere giden merkez; bileşim noktası) |
| `remote` | Uzak düğüm ekranı |
| `settings` | Ayarlar, yedekleme |
| `tasks` | Görev gönder/listele, günlükler |
| `terminal` | Terminal ekranı · `domain/`: terminal biçimleyici |
| `wasm` | WASM modülleri, betik düzenleyici |
| `workflows` | İş akışı ekranı · `domain/`: doğrulayıcı |
| `workspace` | Dosyalar ekranı · `domain/`: dosya biçimleyici |

Birden fazla özellik tarafından kullanıldığı için `core/` içinde kalanlar: `app_error`, `app_log`, `agent_capabilities`
(ayrıca `application/` kullanıyor), `approval_format` (agent + terminal), `lifecycle_poller`.
Ortak widget: `ui/widgets/load_error_banner.dart`. `home` özelliği bilinçli olarak diğer özelliklere bağımlıdır
(yönlendirme merkezi); diğer özellikler birbirine yalnızca gerektiğinde bağımlıdır (ör. `wasm` → `tasks`).

## Servis sınırı (Faz 1)

Tüm Rust I/O `ServiceLocator` üzerinden:

| Servis | Arayüz | Frb / Stub |
|---|---|---|
| Workspace | `WorkspaceService` | `FrbWorkspaceService` / `StubWorkspaceService` |
| Git | `GitService` (+ `diff`) | `FrbGitService` / `StubGitService` |
| Agent | `AgentService` | `FrbAgentService` / `StubAgentService` |
| Terminal | `TerminalService` | `FrbTerminalService` / `StubTerminalService` |
| Task | `TaskService` | `FrbTaskService` / `StubTaskService` |
| Workflow | `WorkflowService` | `FrbWorkflowService` / `StubWorkflowService` |
| Audit | `AuditService` | `FrbAuditService` / `StubAuditService` |
| Remote | `RemoteService` | `FrbRemoteService` / `StubRemoteService` |
| Wasm | `WasmService` | `FrbWasmService` / `StubWasmService` |

Workbench ve legacy ekranlar `AetherApi` görmez. Legacy ekranlar `ServiceScope` → `RuntimeGateway` / domain servisleri kullanır.
`RuntimeGateway` geçici yüzeydir; zamanla `TaskService` / `WorkspaceService` vb. lehine küçültülür.

## God dosya parçalama (Faz 2)

`part` / `part of` ile private widget'lar korundu; davranış değişmedi.

| Ana dosya | Parçalar | Not |
|---|---|---|
| `ui/views/agent/agent_panel.dart` (~119) | chrome, chat, plan, changes, approvals, composer | 1311 → parçalı |
| `features/workflows/.../workflow_screen.dart` (~217) | builder, cards | |
| `features/ai_providers/.../ai_settings_screen.dart` (~103) | active_model, provider_card | `provider_card` ~569 satır (tek StatefulWidget; form state'e sıkı bağlı) |
| `features/tasks/.../task_list_screen.dart` (~278) | filters, card, detail | |

## Çift arayüz (Faz 3)

- `kUseWorkbench` kaldırıldı; varsayılan home her zaman `AetherWorkbench`.
- `/legacy` rotası yalnızca debug/smoke için `HomeScreen` açar.
- `ServiceScope` tüm ağacı sarar; feature ekranları `ServiceScope.of(context).gateway` veya domain servisleri kullanır.

## RuntimeGateway kaldırıldı

Home metrik / onay rozeti `RemoteService` + `AgentService` poll ile çalışır.
`RunDebugView` görev / workflow / WASM / remote ekranlarını sidebar içinde sekmeli gösterir.

## Durum yönetimi (Faz 4)

Tek model — üç stil yasak:

| Katman | Araç | Ne için |
|---|---|---|
| Workbench uygulama durumu | `AetherApplication` + `AppState` + servis stream'leri | workspace, git, agent oturumu, panel, navigation |
| Domain I/O | `ServiceLocator` / `ServiceScope` / `*ServiceProvider` | task, workflow, audit, remote, wasm, dosya, terminal |
| Yerel UI ephemera | `setState` (sınırlı) | tab seçimi, form alanı, expand, picker busy |

**Yasak / kaçınılacak**
- Ekrandan `AetherApi` çağırmak
- Aynı ekranda hem servis state hem de kopya `setState` listesi tutmak
- Yeni kodda üçüncü bir global store (GetX, Bloc) eklemek

**Riverpod**
- `applicationProvider` / `appStateProvider` / `*ServiceProvider` — isteğe bağlı köprü
- Feature ekranları `application/providers` import etmez; `ServiceScope` kullanır
- Workbench `ui/shell|views` Riverpod veya `app.listen` / selector kullanabilir

**setState politikası**
- İzinli: composer text, chip seçimi, dialog local flag
- Taşınmalı: sunucu listeleri, session status, approval kuyruğu → `*Service`

Agent paneli setState yalnızca tab / caps / composer için; oturum verisi `AgentService`.

## Temizlik (Faz 5)

- `/legacy` rotası ve production `HomeScreen` girişi kaldırıldı.
- `AetherColors` (`legacy_app_theme.dart`) **@Deprecated** — yeni kod `AetherThemeTokens` kullanır.
- Feature ekranlarına `embedded` bayrağı: Workbench sidebar'da AppBar gizlenir (`RunDebugView`).
- CI: `tool/check_file_sizes.sh` (features + ui/views + ui/shell, varsayılan 450; CI'da 600).
- Mimari test: workbench UI (`ui/shell|views|…`) `legacy_app_theme` import edemez.

## Son temizlik (Faz 5+)

- `AetherColors` çağrıları semantic token / açık renklere taşındı; `legacy_app_theme.dart` silindi.
- `features/home` kaldırıldı.
- Birçok feature ekranı `AetherLoadingView` kullanıyor.
- `agent_screen` / `files_screen` parçalandı; `FileEditorScreen` ayrı dosya.

## Kalite kapısı (Faz 6)

Bkz. `docs/AetherOS_Faz6_Kalite_Checklist.md`.

- Light tema varsayılan; shell/token/responsive/a11y maddeleri karşılandı.
- Mimari test + CI size guard + analyze kapısı aktif.
- Kalan: cihaz smoke, `ai_settings_provider_card` parçalama, sabit metin rengi temizliği.

## Sıradaki işler

- Kalan inline loading göstergelerini `AetherLoadingView` / `AetherEmptyView` ile değiştir.
- `ai_settings_provider_card` formunu ayırıp size guard limitini 450'ye düşür.
- Feature ekranlarında kalan koyu sabit metin renklerini (`Color(0xFFFFFFFF)` vb.) tema token'larına bağla.

## Güncel iş akışları (Ekim 2026)

- **Görev iptali:** Rust `cancel_task` → `AetherApi.cancelTask` → `TaskService.cancel` → görev kartı/detay.
  İptal edilebilir durumlar `features/tasks/domain/task_state.dart` içinde (Rust `TaskState` ile birebir; testle korunur).
- **Terminal onayı:** `FrbTerminalService` politika kapısıdır: `deny` çalışmaz, `ask` yalnızca UI diyaloğu
  (`TerminalService.confirmHandler`, `ui/widgets/terminal_confirm_dialog.dart`) ya da gösterilen komuta karşılık gelen
  tek kullanımlık `confirm <komut>` ile çalışır. Bkz. `test/terminal_policy_test.dart`.
- **WASM → agent aracı:** agent ekine `.wasm` eklenince `AgentWasmRegistrar` modülü yükler, export'lardan giriş noktasını
  seçer (`core/wasm_inspect.dart`), `register_agent_script` ile kaydeder ve `wasm_execution` yetkisini verir.
  Modül ekranından da elle kaydedilebilir. Çalıştırma kararı (risk/onay) Rust'tadır.
- **Açık/koyu tema:** feature ekranlarında birincil metin rengi verilmez (tema'dan miras); ikincil renkler
  `AetherAdaptive`. Yeni kodda `AetherThemeTokens.of(context)` tercih edilir; `Colors.white*` kullanılmaz.
- **Başlangıç bildirimi:** açılışta yüklenemeyen AI sağlayıcıları `main.dart` içinde SnackBar ile bildirilir.
