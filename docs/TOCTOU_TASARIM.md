# TOCTOU tasarım notu — workspace yazma yolu

Kapsam: `mekanzeka-workspace` (agent'ın dosya araçları). Terminal alt süreçleri ayrı bir sınıf (aşağıda).

## Mevcut durum (kodu okuyarak)

Tüm değiştiren işlemler **denetle → uygula** biçiminde: `path_guard::resolve*` yolu doğrular, sonra
yol **string** olarak `fs::create_dir_all` / `atomic_write` / `fs::rename` / `fs::remove_*` ile kullanılır.
Doğrulama ile kullanım arasında dizin bileşeni symlink'e çevrilirse işlem kökün dışına taşar.

| # | Pencere | Durum |
|---|---|---|
| T1 | `atomic_write` tmp adı tahmin edilebilirdi (`.ad.mekanzeka-write-<pid>.tmp`) ve `File::create` symlink izlerdi → bırakılmış symlink ile **yarışsız** dış dosyaya yazma | **Kapatıldı (Faz 1)** |
| T2 | Aynı süreçte eşzamanlı yazmalar aynı tmp'yi açıp keserdi → hedef dosya yırtılması (saldırı gerekmez) | **Kapatıldı (Faz 1)** |
| T3 | `resolve` → `create_dir_all`/tmp açma arasında üst dizin bileşeninin symlink'e çevrilmesi | Açık — Faz 2 |
| T4 | `rename`: iki yol da ayrı doğrulanır, sonra yol-tabanlı `rename`; hedef kontrolü ile rename arasında yarış (varsa sessizce ezer) | Açık — Faz 3 |
| T5 | `delete`: `remove_dir_all(path)` — son bileşen güvenli, ama üst bileşenler yarışa açık | Açık — Faz 3 |

Saldırgan kim? Aynı workspace'te eşzamanlı çalışan başka bir agent/terminal komutu, `git checkout` ile gelen
symlink'ler, içe aktarılan arşivler. `path_confinement` terminal argümanları için symlink oluşturmayı zaten
zorlaştırıyor (dış hedefli `ln -s` reddedilir) ama git/arşiv/başka süreç yolunu kapatmaz.

## Çözüm: fd-göreli işlemler (yalnız Unix: Linux, Android, macOS)

Ana fikir: yolu string olarak yeniden çözmek yerine, **kök dizini bir kez fd olarak aç** ve her bileşeni
`openat(dirfd, bileşen, O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC)` ile ilerle. Bileşen symlink ise `ELOOP` →
reddet. Elde edilen son `dirfd` üzerinden:

- yaz: `openat(dirfd, tmp, O_CREAT|O_EXCL|O_WRONLY|O_NOFOLLOW)` → `fsync` → `renameat(dirfd, tmp, dirfd, ad)`
- mkdir: bileşen bileşen `mkdirat` + `openat(O_NOFOLLOW)`
- sil: `unlinkat(dirfd, ad, 0 | AT_REMOVEDIR)`; boş olmayan dizin için fd-göreli özyineleme
- taşı: `renameat(fromfd, ad, tofd, ad)` (hedef varsa `RENAME_NOREPLACE` — Linux `renameat2`)

Doğrulama ile kullanım artık **aynı fd** üzerinde olduğu için araya giren symlink değişikliği etkisiz.
Bu T3–T5'in tamamını kapatır. `path_guard::resolve` yine kalır (hata mesajları, `.git` koruması, ön filtre);
güvenlik sözleşmesi fd katmanına taşınır.

Bağımlılık: `libc = "0.2"` (zaten ağaçta: `mekanzeka-terminal` kullanıyor; cargo-deny etkilenmez).
Unix dışı (Windows): mevcut yol-tabanlı davranış + belgelenmiş sınır.

## Fazlar

1. **Faz 1 (yapıldı):** `atomic_write` sertleştirme — `create_new` + benzersiz ad. T1, T2. Yeni bağımlılık yok.
2. **Faz 2:** `SecureDir` (libc `openat` sarmalayıcısı) + `write_file`, `create_file`, `create_dir`, `import_file`. T3.
3. **Faz 3:** `rename`, `delete` (özyinelemeli). T4, T5. Linux'ta `renameat2(RENAME_NOREPLACE)`;
   Android/macOS'ta `linkat`+`unlinkat` yedeği ya da kabul edilmiş küçük pencere (belgelenir).
Not:Faz 1-2-3 tamamlandı.
Test yöntemi (yarışı deterministik yapmak için): çözümleme ile yazma arasına **yalnız testte** derlenen bir
kanca (`#[cfg(test)] static HOOK`) koy; kanca dizin bileşenini dışarı işaret eden symlink'le değiştirsin;
yazmanın **başarısız olduğunu ve dışarıda hiçbir dosya oluşmadığını** doğrula. Faz 2/3 testleri bu kancayla yazılır.

## Terminal alt süreçleri (bu işin DIŞINDA)

Terminal komutları dış programdır; `openat` onların dosya erişimini sınırlayamaz. Gerçek hapis için OS sandbox:
Linux masaüstü → Landlock (çekirdek ≥ 5.13) / namespaces; Windows → Job Object + restricted token;
Android → uygulama sandbox'ı zaten sınır (Play Store sürümünde süreç yok, yalnız builtin).
Bu, `docs/IS_LISTESI.md` bölüm D ile birlikte ele alınır.
