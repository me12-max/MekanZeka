# MekanZeka — Cihaz Smoke Checklist

Bu belge CI APK artifact’ı ile birlikte yayınlanır.  
**Build:** `${BUILD_NUMBER}` · **Branch:** `${BRANCH}` · **FRB hash:** `${FRB_HASH}`

Kurulum: uygulamayı **tamamen kaldırıp** yeni APK’yı yükleyin (arm64-v8a tercih).

---

## 0. Açılış

- [ ] Uygulama crash olmadan açılıyor
- [ ] FRB content-hash hatası **yok**
- [ ] Workbench / ana kabuk görünür
- [ ] Light tema varsayılan (veya kayıtlı tercih)

## 1. AI provider rehydrate

- [ ] Ayarlar → bir cloud provider (ör. OpenAI) API key + model kaydet
- [ ] Uygulamayı **force-stop** / tamamen kapat
- [ ] Yeniden aç → rehydrate SnackBar/hata **yok** (`lastRehydrateErrors` boş)
- [ ] Chat ile kısa bir istek başarılı

Ollama (opsiyonel):

- [ ] Host kaydet → restart → model listesi / chat

## 2. WASM → task → fail → retry → cancel

- [ ] WASM modül yükle (`.wasm`)
- [ ] Görev gönder (entrypoint)
- [ ] Durum: Queued / Executing görünür
- [ ] Bilinçli fail (veya hatalı entrypoint) → **Failed** + hata mesajı
- [ ] **Resubmit / retry** → yeni task id, aktif durum
- [ ] Aktif görevde **Cancel** → `Cancelled`
- [ ] Bitmiş görevde Cancel etkisiz / false

## 3. Terminal policy

- [ ] `ask` komut → onay diyaloğu **veya** `confirm <komut>` istemi
- [ ] Onay → komut bir kez çalışır
- [ ] Aynı `confirm` tekrarı **tek kullanımlık** (ikinci kez çalışmaz)
- [ ] UI **Reddet** → çalışmaz
- [ ] `deny` policy komut → asla çalışmaz (confirm ile de)

## 4. Agent + WASM tool (opsiyonel)

- [ ] Chat/agent ekine `.wasm` ekle → tool register
- [ ] Objective notlarında tool adı / entrypoint görünür
- [ ] Geçersiz wasm → soft fail (crash yok)

## 5. Workbench smoke

- [ ] Dosya gezgini açılır / boş klasör empty state
- [ ] Editör dosya açar, dirty / kaydet
- [ ] Command palette açılır
- [ ] Tema light/dark geçişi bozulmaz

## Sonuç

| Bölüm | Geçti | Not |
|------|-------|-----|
| 0 Açılış | ☐ | |
| 1 AI | ☐ | |
| 2 WASM/Task | ☐ | |
| 3 Terminal | ☐ | |
| 4 Agent WASM | ☐ | |
| 5 Workbench | ☐ | |

**İmza / tarih:** _______________

Otomatik suite (FRB gerekmez): `cd flutter_app && bash tool/run_smoke.sh`
