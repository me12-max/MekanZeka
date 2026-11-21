# Yoza / MekanZeka — Faz Planı

Hedef: Cursor ve benzerlerine rakip, **mobil öncelikli** (sonra tablet, desktop) yönetilen (governed) kodlama agent'ı.
Farklılaştırıcı: capability → risk → onay → audit hattı (bkz. `ROADMAP.md`).

Kural: her faz kendi hedefi içinde kalır. Dışına taşan fikirler "Park listesi"ne yazılır, ilgili faza taşınır.
Bekleyen girdiler: **intent modülü** ve **editör** kullanıcıdan gelecek; Faz 4'te entegre edilir.

| Faz | Başlık | Neden bu sırada |
|---|---|---|
| 1 | Agent çekirdek güvenilirliği (Rust) | Agent'ın gerçek işi doğru yapması her şeyin temeli; en yüksek etki / en düşük risk |
| 2 | Agent araç yüzeyi | Cursor paritesi: git yazma, tanılama, workflow aracı |
| 3 | Agent UX (Flutter) | Kullanıcının gördüğü: gerçek plan/adım akışı, dosya değişiklikleri, diff onayı |
| 4 | Editör + intent entegrasyonu | Kullanıcı modülleri gelince; mobil editör deneyimi |
| 5 | LSP / Problems | Kod zekâsı: tanılama, tanıma git, tamamlama |
| 6 | Platform yayılımı | iOS, tablet düzeni, desktop, web; CI matrisi |
| 7 | Kalıcılık, çoklu agent, kurumsal | Registry kalıcılığı, bellek, WASM imza, tenant |

## Faz 1 — Agent çekirdek güvenilirliği (Rust)  ✔ tamam (cargo test 463 yeşil)
Hedef: otonom döngü gördüğü bilgiyle karar versin, yazdığı içerik kesilmesin, script araçları dürüst olsun.
1. `format_history`: sabit 200 karakter kırpması yerine **bütçeli** geçmiş (son adım geniş, eskiler dar, toplam sınırlı).
2. `plan_next` yanıt token sınırı 512 → 2048 (uzun `workspace_write`/`patch` içeriği kesilmesin).
3. `ScriptTool`: `description()` (argümansız sözleşme AI'ye bildirilir), `Box::leak` yerine tekil önbellek (`intern`).
4. Birim testleri + `cargo test`.

Faz dışı (Park): script argümanlarının WASM'a gerçek aktarımı (host ABI tasarımı gerekir → Faz 2/7).

## Faz 2 — Agent araç yüzeyi  ✔ tamam (CI doğrulaması bekleniyor: 2c)
- **2a (yapıldı):** `workspace_git_stage`, `workspace_git_unstage`, `workspace_git_commit` (commit her zaman onaylı; `.git` ve
  dışarı yol reddedilir; capability = `workspace_write`).
- **2b (yapıldı):** `workflow_run` (her çağrıda onay, ≤50 adım) ve `workflow_status` araçları — `workflow_execution` capability'sine ilk gerçek araç. `bridge/workflow_tool.rs`.
- **2c (yapıldı):** `workspace_read` artık satır penceresi döndürür (varsayılan 8000, azami 10000 karakter; `window.next_start_line` ile devam). Önceden >128 KiB dosya hiç okunamıyordu; sert tavan 1 MiB. Araç çıktı tavanı 12000, planlayıcı son-adım bütçesi 12000 (agent'ın gördüğü = aracın ürettiği).

Faz dışına taşınanlar: `workspace_get_diagnostics` köprüsü → Faz 5 (LSP olmadan anlamsız); onayda diff/dry-run önizleme → Faz 3 (UX).

## Faz 3 — Agent UX (Flutter)  ✔ 3a–3e tamam (3d/3e: CI bekliyor)
- **3a (yapıldı):** Plan sekmesi artık sahte "Plan/Execute/Verify" değil, denetimden türetilen GERÇEK adımlar
  (`agent_audit_projection.dart`, saf Dart). Bekleyen onay = çalışıyor, reddedilen = başarısız, canlıyken "Sonraki adım planlanıyor".
- **3b (yapıldı):** "Dosyalar" sekmesi dolduruldu: başarılı yazma/yama/oluşturma/silme/taşıma çağrılarından A/M/D listesi
  (oluşturulup silinen düşer). Etkinlik listesi gürültüden arındırıldı (yalnızca araç çağrıları; yol + risk etiketi dolu).
- **3c (yapıldı):** Onay kartında önizleme: yazılacak içerik (+ satırları), bul→değiştir farkı (- / +), silme/taşıma/commit/workflow özeti.
  Terminal eskisi gibi `$ komut`.
- Küçük düzeltme: `denied` durumundaki oturum için yoklama durduruldu (önceden sonsuz yoklanıyordu).
- **3d:** Faz 4 bölümünün sonundaki "Faz 3d" notuna bak (satır içi diff + toplu onay/reddet yapıldı).
- **Faz dışı (Park):** streaming yanıt (Rust provider akışı gerekir → Faz 2'ye geri/ayrı Rust işi).

## Faz 4 — Editör + intent  ✔ 4a–4f tamam
- **4a Intent crate (yapıldı):** `mekanzeka-intent` v0.4 (petek-intent) yerleştirildi. Termux'ta 74+59 test yeşil, clippy temiz.
  Değişiklikler: `reqwest`/`EvrenLlm`/örnekler çıkarıldı (Docker `--locked` + "intent ağa çıkmaz" garantisi); edition 2021 (doğrulanan).
- **4b Niyet yönlendirmesi (yapıldı):** `agents/planning/intent_advice.rs` — otonom döngüde planlayıcı prompt'una hedef kontrol
  listesi + zorunlu kısıtlar + risk/belirsizlik notu eklenir. Yalnızca ipucu; yetki vermez, bloklamaz, hatada hedef aynen gider.
  Özgün hedef onay/denetim kayıtlarında değişmez.
- **4c Planlayıcı kuralları (yapıldı):** workspace_* araçları tercih edilir, yorumlayıcılar yasak, "boşaltmak silmek değildir",
  çok parçalı hedefte HER parça bitmeden done denmez (gözlenen: "aktar sonra sil" → sil atlandı).
- **4d Editör (yapıldı):** `re_editor` tabanlı editör `ui/widgets/mekan_code_editor.dart` (mimari testi `editor/` → `ui/` yasağı
  nedeniyle taşındı). Düzeltmeler: dil tanıma (`.py/.js/.sh…` renklenmiyordu), `strict-casts` tip hataları, tuş başına tam-metin
  undo yığını yerine editörün kendi geçmişi + debounce'lu belge aktarımı, kaydetmeden önce `flush`, çoklu imleç yalnızca masaüstü.
- **4e Diff gutter (yapıldı, CI bekliyor):** `lineMarks(before, after)` (`line_diff.dart`) + `editor_area.dart` ana bilgisayarı: agent'ın son geri alınmamış metin değişikliği, editördeki metin agent'ın bıraktığıyla BİREBİR aynıyken kenarda eklenen/değişen/silinen satırları işaretler (kullanıcı düzenlediyse gizlenir). Büyük girdide (n·m > 250k) yanlış işaret yerine boş. İlk sürümde şerit sabit satır yüksekliğiyle çiziliyordu ve APK'da yanlış yere düştü; 4f'de editörün kendi satır geometrisiyle (`CodeLineRenderParagraph.top/height`) ve yerleşime katılmadan (Stack) çiziliyor.
- **4f (yapıldı, CI/APK bekliyor):** (1) diff şeridi geometri düzeltmesi (yukarıda). (2) Açık dosya agent tarafından değişince, editörde yerel düzenleme YOKSA "Dosya dışarıdan değişti" diyaloğu çıkmaz, dosya sessizce yeniden yüklenir; yerel düzenleme varken ya da dosya silinince eskisi gibi sorar.
- **Sonraki:** (i) ~~intent'i Flutter'a göstermek~~ → Faz 3f ile yapıldı;
  (ii) model destekli intent: host `StructuredLlm`'ini `ProviderRouter` üzerinden uygulamak (async↔sync köprü: `spawn_blocking`);
  (iii) ~~diff gutter~~ → Faz 4e ile bağlandı (git'siz, değişiklik günlüğünden).

## Faz 5 — LSP / Problems  ✔ tamam (mobil: yerleşik denetim; LSP/derleyici tanıları uzak çalışma alanı gerektirir)
Dil sunucusu kaydı (mobilde uzak/gömülü strateji), `ProblemsState` beslemesi, agent'a tanılama.
- **Durum tespiti:** Rust'ta LSP istemcisi (`StdioLanguageServer`), kayıt defteri ve tanılama deposu vardı ama hiçbir sunucu kayıtlı değildi;
  Flutter `ProblemsState` hiç beslenmiyordu; panel yalnızca sayı yazıyordu.
- **5a Yerleşik denetim + Problems paneli (yapıldı, CI bekliyor):** `workspace_core/src/lint.rs` — bağımlılıksız, her platformda çalışır
  (telefonda dil sunucusu gerekmez): `json` (serde_json, satır/sütunlu), parantezli diller (`rs js jsx ts tsx mjs cjs dart java kt cs swift c h cpp cc hpp go css scss`) ve
  `py` için `()[]{}` dengesi (dize/yorum/regex/şablon/ham dize atlanır). Emin olamadığında (kapanmamış dize) parantez tanılarını SUSTURUR
  (yanlış alarm yok). `Workspace::problems_for(path)` = yerleşik denetim + LSP önbelleği; agent aracı `workspace_get_diagnostics` (tek dosya) da bunu döner.
  Köprü `workspace_problems(path)` (1 tabanlı konum). Flutter: `WorkspaceService.problems`, `MekanApplication.refreshProblems`
  (açma/kaydetme/yeniden yükleme sonrası; kapanan dosyaların satırları sonraki yenilemede atılır), Problems paneli listesi (hata→uyarı sırası,
  dokununca dosyayı açıp satıra gider: `EditorController.reveal`), panel rozeti.
- **5b (tamam):** ✔ mobil Sorunlar şeridi + alt sayfa; ✔ yazarken (600 ms debounce, kaydetmeden) denetim (`workspace_problems_text`); ✔ editör kenarında sorunlu satır noktaları; ✔ Problems'te "Agent'a düzelttir"; ✔ durum çubuğu sayacı tıklanabilir (masaüstü); ✔ JSON hata mesajları Türkçe. Dalgalı alt çizgi (squiggle) parkta.
- **5c (tamam, CI doğrulaması bekliyor):** `.yoza/lsp.json` (bkz. `docs/LSP.md`) → onay ekranı → `StdioLanguageServer` kaydı; okuyucu iş parçacığı + `publishDiagnostics` → Problems; istek zaman aşımları. Android'de gömülü sunucu yok; uzak strateji Faz 6/7.
- **5d (kısmen tamam):** ✔ Rust + köprü: `lsp_hover` / `lsp_definition` / `lsp_completion` (kaydedilmemiş metinle); ✔ komut paleti: "Tanıma git", "Sembol bilgisini göster". **Kalan:** tamamlama listesinin editörde açılması (re_editor prompt API), F12/hover kısayolu, sunucudan itilen tanıları anında göstermek (olay akışı).
- Bilinen sınır: denetleyici derleyici değildir (tip/anlam hatası görmez); dosyanın tamamı değil yalnızca açık dosyalar taranır;
  `cargo` bağımlılığı eklenmedi (`syn`/`toml` yalnızca dolaylı; doğrudan eklemek `Cargo.lock` + `--locked` gerektirir).

## Faz 6 — Platform yayılımı  ← şimdi
iOS/desktop/web iskeleti, tablet iki panel düzeni, klavye/pointer, CI matrisi.
- **6a (tamam, CI bekliyor):** tablet (600–899 px) iki panel: düzenleyici + agent yan yana. Activity bar'daki Agent düğmesi ikinci paneli açıp kapatır; tablette ikisi sığmadığı için dosya paneli açılınca agent kapanır, agent açılınca dosya paneli gizlenir (`effectiveSidebars`); agent paneli ekranın en fazla %45'i.
- **6b (kısmen tamam, CI bekliyor):** klavye: F12 = Tanıma git, Ctrl/Cmd+Alt+I = Sembol bilgisi, Ctrl/Cmd+Shift+M = Sorunlar (mobilde alt sayfa); tuş atamaları ↔ komut kaydı testi. **Kalan:** fare üstü (hover) ile otomatik sembol bilgisi, tablet yatay (≥900) düzeni gözden geçirme.
- 6c: CI matrisi (clippy sürümü sabitleme, Node 20 uyarıları), 6d: iOS/desktop/web iskeleti.

## Faz 7 — Kalıcılık ve kurumsal
Script/workflow registry kalıcılığı, agent belleği, `AgentManager` kotaları, WASM imza doğrulama, tenant izolasyonu.

## Park listesi (faz dışı notlar)
- **Uzak çalışma alanı (Faz 6/7):** APK yalnızca kendi uygulama klasöründe çalışır (`getApplicationDocumentsDirectory`); Termux'taki proje ve `cargo`/`rust-analyzer` ona görünmez. LSP (5c/5d) ve `cargo check --message-format=json` tanıları, çalışma alanı Rust çalışma zamanının (Termux/sunucu/cluster) bulunduğu makinede olunca anlamlı. Telefondaki tek doğrulama yolu şimdilik yerleşik denetim; derleyici hataları için CI (Actions) kullanılır.
- Tamamlama listesinin editörde açılması (5d kalanı), F12/hover kısayolu, itilen tanıların anında gösterimi.
- Feature hijyeni: iki WASM backend birlikte açılınca derleme hatası (`--all-features`); `compile_error!` koruması (Faz 6).
- `terminal` çıktısı için de pencere/devam imleci (şu an düz kırpma) → Faz 3/7.
- `workspace_search`/`list` çıktısı için sayfalama (offset) → Faz 3.
- Yeni clippy (1.99) doc-list lint'leri `workspace_core/src/git/{backend,libgit}.rs` yorumlarında düzeltildi; CI'da clippy sürümü sabitlenmeli (Faz 6).
- Flutter `frb_generated.dart` eski görünüyor (codegen CI'da yenileniyor; tekrar kontrol).
- Ayarlar'daki "yakında" bölümleri (Faz 4/6).
- Düzeltme: AI sağlayıcı yokken otonom döngü **zaten** dürüstçe hata veriyor (önceki raporumda yanlış söylemiştim);
  boş "fallback" yalnızca router'ın hiç verilmediği iç yolda kalıyor.
- Editör diff gutter'ı satır konumunu sabit satır yüksekliğinden hesaplar (sarma/katlama varken kayar); re_editor'ın paragraf
  geometrisiyle doğrulanmalı (SDK gerekir). `diffLines` henüz hiçbir yerden beslenmiyor (Faz 3d).
- Editör: `canUndo/undo/redo` ve `CodeIndicatorValueNotifier` re_editor 0.10 API'sine dayanır; ilk `flutter analyze`'da doğrula.
- İntent: model destekli çıkarım host'ta bağlı değil (yalnızca sezgisel). `IntentPlanContract` (sürümlü DTO) Flutter'a açılmadı.
- Silme gözlemi: reddedilen `terminal` komutundan sonra planlayıcı `workspace_delete` yerine dosyayı boşalttı (4c ile prompt düzeltildi; gerçek model davranışı APK'da doğrulanmalı).
- **Faz 3d (yapıldı, CI bekliyor):** Dosyalar sekmesinde satır içi `git diff` (isteğe bağlı, "Diff göster (+N −M)"); depo yoksa/dosya izlenmiyorsa
  bunu söyler. Onaylar sekmesinde ≥2 bekleyen varken "Rutin olanları onayla" (yüksek/kritik HARİÇ) ve "Tümünü reddet".
- **Faz 3f (yapıldı, CI bekliyor):** `intent_preview` köprüsü + gönderim öncesi "Küçük bir netleştirme" penceresi. Yalnızca sezgisel analiz belirsizlik
  sorusu ürettiyse çıkar; "Düzenle" (metin korunur) / "Olduğu gibi gönder" / "Gönder" (cevap hedefe not eklenir). Hata/panik → fail-open.
  Yetki vermez, onay hattını etkilemez. Model destekli çıkarım hâlâ Park.
- **Faz 3e (yapıldı, derleme/CI bekliyor):** Rust `change_journal` (sınırlı, bellek içi): workspace yazma/yama/silme/taşıma araçları
  önce/sonra içeriği kaydeder; köprü `agent_changes` / `agent_revert_change`. Flutter satır içi diff önce günlüğe (git'siz), yoksa `git diff`e bakar;
  "Geri al" yalnızca dosya hâlâ agent'ın bıraktığı haldeyse çalışır. Sınırlar: günlük yalnızca bellekte (uygulama kapanınca gider),
  klasör silmeleri geri alınamaz, çok büyük/ikili dosyalar saklanmaz (`clipped`).
- CI notları (Faz 7'ye yakın): GitHub Actions'ta Node 20 kullanımdan kalkıyor (action sürümlerini Node 24 destekli olanlara yükselt); `ubuntu-latest` yeni sürüme taşınacak (`ubuntu-24.04` gibi sabitle).
- Silme dersi (3f APK testi): `workspace_delete` yalnızca `workspace_mutate` açıkken görünür; kapalıyken agent `terminal rm`'e sapıp başarısız oldu ve yine de "silindi" dedi. Çözüm: gönderim öncesi eksik-yetki penceresi (`capability_hints.dart`) + planlayıcıya "yalnızca listelenen araçlar, başarısız adım = bitmedi" kuralları. Park: başarısız adımdan sonra `done` özetini Rust tarafında doğrulayan bir koruma.
- Faz 3g (APK testinde silme doğrulandı): Composer'da yazarken gecikmeli "Niyet" kartı (hedef listesi, kısıtlar, risk, belirsizlik); `intent_preview` artık analiz edilebilen her hedef için döner. Netleştirme penceresi yalnızca belirsizlikte çıkar.
- Park (Faz 4 sonrası): model destekli intent (ProviderRouter, `spawn_blocking`); önce gerçek kullanımda ihtiyaç doğrulansın. Analiz uyarıları (~40 info: const önerileri, mekanzeka.dart gereksiz cast'ler) toplu temizlik.
