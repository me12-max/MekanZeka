# GitHub akışı (ajanın commit / PR / workflow işleri)

**Doğrulama durumu (2026-11-02):** Bu belge kaynak koddan (`src/github/*`, `src/agents/tools/github_*`,
`flutter_app/lib/features/github/*`) çıkarılmıştır; belge yazılırken derleme/test **çalıştırılmadı**.
Gerçek bir test reposunda uçtan uca deneme (dal → commit → PR → workflow) **henüz yapılmadı**
(bkz. `IS_LISTESI.md` C bölümü). Sayısal değerler için kaynak: `src/github/guard.rs`.

## 1. Genel görünüm

```
Model ──▶ AgentTool (gh_*) ──▶ Governor (yetenek + risk + onay) ──▶ guard.rs (saf kurallar) ──▶ client.rs (REST)
                                       │                                                   │
                                  onay diyaloğu (Flutter)                          api.github.com (sabit)
```

- Model hiçbir zaman token görmez; token yalnızca `github::GithubConfig` içinde (bellekte) durur.
- Yazma araçları `AgentCapability::GithubAccess` ister ve **High** risktir → her çağrı onaya düşer
  (`CallVerdict::Ask`); geçersiz argüman onaydan önce `Deny` edilir.
- API tabanı koda **sabit** (`https://api.github.com`): token'ı başka sunucuya yönlendirmek için
  ortam değişkeni/ayar yoktur. Test sahte sunucusu yalnız `#[cfg(test)]` altındadır.

## 2. Araçlar

| Araç | Ne yapar | Risk |
|---|---|---|
| `gh_repo_ls`, `gh_file_get` | Repo dizini listele / dosya oku | Low (Allow) |
| `gh_workflow_list`, `gh_run_list`, `gh_run_status`, `gh_run_log`, `gh_run_wait` | Actions okuma | Low (Allow) |
| `gh_workflow_dispatch` | Workflow tetikle (yalnız izinli dallar) | High (Ask) |
| `gh_file_push` | Tek dosya commit'i (`put_file`) | High (Ask) |
| `gh_files_push` | Çok dosyalı değişiklik | High (Ask) |
| `gh_pr_create` | PR açar; hedef her zaman varsayılan dal, **birleştirme yapmaz** | High (Ask) |

## 3. Koruma katmanı (`guard.rs`)

Model'e güvenmeden, deterministik ve ağsız fonksiyonlar:

- **Korumalı dallar** push'a kapalı: `main, master, trunk, develop, development, production, prod, stable, head`,
  `release/`, `release-`, `releases/`, `hotfix/` önekleri; repo'nun varsayılan dalı ayrıca API'den sorulur.
  Ajan yalnız ayarlardaki **izinli dallara** yazabilir (en az bir tane zorunlu).
- **Hassas yollar** (`.env`, anahtar/keystore, credentials …) → `is_sensitive_path`.
- **CI-hassas yollar** (`.github/**` vb.) → `is_ci_sensitive`: yasaklanmaz ama onay metninde uyarı çıkar.
- **Sır taraması** (`scan_content` / `find_secret`): ikili dosya, token, özel anahtar, bulut anahtarı biçimleri → push reddedilir.
  Ayarlı token'ın kendisi de tam eşleşmeyle aranır.
- **Saatlik hız sınırı** (kayan pencere): push 10, dispatch 20, PR 5 (`MAX_*_PER_HOUR`).
- **Onay metni** (`describe_push`): boyut, sha256, içerik önizlemesi.

## 4. Token yaşam döngüsü

1. Kullanıcı Ayarlar → GitHub'a repo (`sahip/ad`), token ve izinli dalları girer.
2. Flutter `GithubService.save` token'ı **yalnız `flutter_secure_storage`** içine yazar; Rust'a `set_github_config` ile verir
   (doğrulama: repo biçimi, token 20–255 karakter ve boşluksuz, geçerli dal adları).
3. Uygulama her açılışta `GithubService.rehydrate()` ile yapılandırmayı Rust'a yeniden verir (Rust'ta kalıcılık yok).
4. `clear` hem secure storage'ı hem bellekteki yapılandırmayı siler.
5. `GithubConfig` için `Debug` elle yazıldı (token `***`); hata metinleri `util::mask_secrets` ile maskelenir.

## 5. Hata ve hız sınırı davranışı

`client.rs` 429'u ve mesajı "rate limit" diyen 403'ü hız sınırı sayar, `Retry-After` başlığını okur ve kullanıcıya
beklenecek süreyi söyleyen bir metin döndürür. 404 için ipucu metinleri vardır (token yetkisi / repo adı).
Otomatik yeniden deneme ve tüm hata metinlerinin kullanıcıya açıklığı **henüz gözden geçirilmedi** (açık iş).

## 6. İddia → test

| İddia | Test |
|---|---|
| Yapılandırma doğrulaması, Debug'da token yok | `github::tests::config_lifecycle_and_validation` |
| Push/PR/dispatch onay + deny kuralları | `github_push_tool`, `github_pr_tool`, `github_files_push_tool`, `github_tool` birim testleri |
| `put_file`, `ensure_branch`, `create_pr`, hata kodları (sahte HTTP) | `src/github/mock_tests.rs` |
| Guard her yazmada devrede | `src/agents/tools/github_flow_tests.rs` |

## 7. Bilinen eksikler

- Gerçek repoda uçtan uca doğrulama yok.
- Flutter: Ayarlar → GitHub akışı ve PR URL'sinin sohbette gösterimi Actions/cihazda doğrulanmadı.
- Yeniden deneme politikası ve hata metinleri gözden geçirilecek.
