use crate::error::{Result, WorkspaceError};
use std::fs::{self, OpenOptions};
use std::io::{ErrorKind, Write};
use std::path::Path;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

/// Aynı süreçteki eşzamanlı yazmaların tmp adları çakışmasın.
static TMP_COUNTER: AtomicU64 = AtomicU64::new(0);

/// Çakışmada yeni ad denenir; bu kadar denemeden sonra vazgeçilir.
const MAX_TMP_ATTEMPTS: usize = 16;

/// Dosya adı sınırı (255 bayt) tmp son ekiyle aşılmasın.
const MAX_NAME_CHARS: usize = 100;

/// Tahmin EDİLEMEYEN tmp adı: pid + süreç içi sayaç + zaman damgası.
///
/// Eski ad (`.ad.mekanzeka-write-<pid>.tmp`) tahmin edilebilirdi: aynı dizine bu
/// adla bir symlink bırakılırsa `File::create` onu izler ve içerik symlink'in
/// gösterdiği DIŞ dosyaya yazılırdı. Ayrıca aynı süreçte iki eşzamanlı yazma
/// aynı tmp'yi açıp keserek hedef dosyayı bozabilirdi.
pub(crate) fn unique_tmp_name(name: &str) -> String {
    let short: String = name.chars().take(MAX_NAME_CHARS).collect();
    let n = TMP_COUNTER.fetch_add(1, Ordering::Relaxed);
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.subsec_nanos())
        .unwrap_or(0);
    format!(
        ".{short}.mekanzeka-write-{}-{n}-{nanos:08x}.tmp",
        std::process::id()
    )
}

/// Atomik yazma: tmp dosyaya yaz → fsync → rename.
/// Aynı dizinde tmp kullanır; çapraz-FS rename riskini önler.
///
/// Güvenlik: tmp `create_new` (O_CREAT|O_EXCL) ile açılır — hedef zaten varsa
/// (symlink dâhil) AÇMAZ, izlemez; ad çakışırsa yeni ad denenir. Son `rename`
/// hedefteki bir symlink'i İZLEMEZ, symlink'in kendisini değiştirir.
///
/// SINIR: bu fonksiyon yolun ÜST dizin bileşenlerini yeniden doğrulamaz; onlar
/// çağıranın (`path_guard::resolve`) sorumluluğundadır. Dizin bileşeninin
/// resolve ile yazma arasında symlink'e çevrilmesi (TOCTOU) fd-göreli
/// (`openat`) yazma gerektirir — bkz. docs/TOCTOU_TASARIM.md.
// Unix'te yazma yolu `securefs` (fd-göreli) üzerinden gider; bu, Unix dışı platformların
// yol-tabanlı yedeğidir (testlerde de kullanılır).
#[cfg_attr(unix, allow(dead_code))]
pub fn atomic_write(path: &Path, content: &[u8]) -> Result<()> {
    let parent = path.parent().ok_or(WorkspaceError::InvalidPath)?;
    fs::create_dir_all(parent)?;

    let name = path.file_name().and_then(|n| n.to_str()).unwrap_or("file");

    let mut attempt = 0;
    let (tmp, mut file) = loop {
        let tmp = path.with_file_name(unique_tmp_name(name));
        match OpenOptions::new().write(true).create_new(true).open(&tmp) {
            Ok(f) => break (tmp, f),
            Err(e) if e.kind() == ErrorKind::AlreadyExists && attempt < MAX_TMP_ATTEMPTS => {
                attempt += 1;
            }
            Err(e) => return Err(e.into()),
        }
    };

    let write_result = (|| -> Result<()> {
        file.write_all(content)?;
        file.sync_all()?;
        Ok(())
    })();
    drop(file);

    if let Err(e) = write_result {
        let _ = fs::remove_file(&tmp);
        return Err(e);
    }

    if let Err(e) = fs::rename(&tmp, path) {
        let _ = fs::remove_file(&tmp);
        return Err(e.into());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Arc;
    use std::thread;

    fn leftovers(dir: &Path) -> Vec<String> {
        fs::read_dir(dir)
            .unwrap()
            .filter_map(|e| e.ok())
            .map(|e| e.file_name().to_string_lossy().into_owned())
            .filter(|n| n.contains(".mekanzeka-write-"))
            .collect()
    }

    #[test]
    fn writes_and_overwrites_without_leftovers() {
        let d = tempfile::tempdir().unwrap();
        let p = d.path().join("a.txt");
        atomic_write(&p, b"bir").unwrap();
        atomic_write(&p, b"iki").unwrap();
        assert_eq!(fs::read(&p).unwrap(), b"iki");
        assert!(leftovers(d.path()).is_empty());
    }

    #[test]
    fn tmp_names_are_unique() {
        let a = unique_tmp_name("f.txt");
        let b = unique_tmp_name("f.txt");
        assert_ne!(a, b);
        assert!(a.len() < 200);
    }

    #[test]
    fn very_long_file_names_still_fit_the_tmp_name_limit() {
        let d = tempfile::tempdir().unwrap();
        let name = format!("{}.txt", "u".repeat(120));
        let p = d.path().join(&name);
        atomic_write(&p, b"x").unwrap();
        assert_eq!(fs::read(&p).unwrap(), b"x");
    }

    #[test]
    fn failed_rename_cleans_up_tmp() {
        let d = tempfile::tempdir().unwrap();
        let target = d.path().join("hedef");
        fs::create_dir(&target).unwrap(); // dosya yerine dizin → rename başarısız
        assert!(atomic_write(&target, b"x").is_err());
        assert!(leftovers(d.path()).is_empty(), "{:?}", leftovers(d.path()));
    }

    /// Eski tahmin edilebilir ad artık kullanılmıyor; yine de o addaki symlink
    /// DIŞ dosyaya yazdırmamalı.
    #[cfg(unix)]
    #[test]
    fn planted_symlink_at_legacy_tmp_name_is_not_followed() {
        use std::os::unix::fs::symlink;
        let d = tempfile::tempdir().unwrap();
        let out = tempfile::tempdir().unwrap();
        let secret = out.path().join("secret.txt");
        fs::write(&secret, "DOKUNMA").unwrap();

        let legacy = d
            .path()
            .join(format!(".a.txt.mekanzeka-write-{}.tmp", std::process::id()));
        symlink(&secret, &legacy).unwrap();

        atomic_write(&d.path().join("a.txt"), b"YENI").unwrap();
        assert_eq!(fs::read_to_string(&secret).unwrap(), "DOKUNMA");
        assert_eq!(fs::read(d.path().join("a.txt")).unwrap(), b"YENI");
    }

    /// Hedef bir symlink ise symlink DEĞİŞTİRİLİR; gösterdiği dosya yazılmaz.
    #[cfg(unix)]
    #[test]
    fn symlink_at_destination_is_replaced_not_followed() {
        use std::os::unix::fs::symlink;
        let d = tempfile::tempdir().unwrap();
        let out = tempfile::tempdir().unwrap();
        let secret = out.path().join("secret.txt");
        fs::write(&secret, "DOKUNMA").unwrap();
        let p = d.path().join("link.txt");
        symlink(&secret, &p).unwrap();

        atomic_write(&p, b"YENI").unwrap();
        assert_eq!(fs::read_to_string(&secret).unwrap(), "DOKUNMA");
        assert!(!fs::symlink_metadata(&p).unwrap().file_type().is_symlink());
        assert_eq!(fs::read(&p).unwrap(), b"YENI");
    }

    /// Eşzamanlı yazmalarda sonuç TAM OLARAK yazılan içeriklerden biridir
    /// (yarım/karışık içerik olamaz) ve tmp artığı kalmaz.
    #[test]
    fn concurrent_writes_to_same_file_never_tear() {
        let d = tempfile::tempdir().unwrap();
        let p = Arc::new(d.path().join("ortak.bin"));
        const SIZE: usize = 256 * 1024;
        let payloads: Vec<Vec<u8>> = (0..8u8).map(|i| vec![b'a' + i; SIZE]).collect();
        let payloads = Arc::new(payloads);

        let handles: Vec<_> = (0..8)
            .map(|t| {
                let p = Arc::clone(&p);
                let payloads = Arc::clone(&payloads);
                thread::spawn(move || {
                    for round in 0..25 {
                        atomic_write(&p, &payloads[(t + round) % 8]).unwrap();
                    }
                })
            })
            .collect();
        for h in handles {
            h.join().unwrap();
        }

        let got = fs::read(&*p).unwrap();
        assert_eq!(got.len(), SIZE);
        let first = got[0];
        assert!(
            got.iter().all(|&b| b == first),
            "içerik karışmış (yırtılma)"
        );
        assert!(leftovers(d.path()).is_empty(), "{:?}", leftovers(d.path()));
    }
}
