//! fd-göreli (openat tabanlı) güvenli yazma — yalnız Unix (Linux, Android, macOS).
//!
//! AMAÇ: `path_guard::resolve` ile gerçek yazma arasındaki TOCTOU penceresini
//! kapatmak. Yolu string olarak yeniden çözmek yerine kökü bir kez dizin fd'si
//! olarak açar ve her bileşene `openat(dirfd, ad, O_DIRECTORY|O_NOFOLLOW)` ile
//! iner. Elde edilen ebeveyn fd'si üzerinde tmp oluşturma, `fsync` ve
//! `renameat` yapılır. Doğrulama ile kullanım AYNI fd üzerinde olduğundan,
//! araya giren bir "dizini symlink ile değiştir" hamlesi işlemi dışarı taşıyamaz:
//! ya zaten açılmış orijinal dizine yazılır ya da `O_NOFOLLOW` reddeder.
//!
//! DAVRANIŞ FARKI (kasıtlı, daha sıkı): mutasyon yolundaki HİÇBİR dizin
//! bileşeni symlink olamaz — kök içine işaret edenler dâhil. `path_guard`
//! içeri işaret eden symlink'e izin verirdi; yazma artık vermez.
//!
//! SINIRLAR (dürüstçe):
//!   - Kök dizinin kendisi `open(root)` ile açılır; kökün ÜST bileşenleri bu
//!     katmanın kontrolünde değildir (kök zaten `canonicalize` edilmiş ve
//!     uygulamaya aittir).
//!   - `CreateNew` modunda "var mı" kontrolü ile `renameat` arasında, AYNI
//!     doğrulanmış dizinde başka bir süreç aynı adı yaratırsa dosya ezilir.
//!     Bu bir kök-dışına-çıkma değil, yalnız kök içi çakışmadır.
//!   - Çocuk süreçlerin (terminal) dosya erişimini sınırlamaz.

use std::ffi::{CStr, CString, OsStr, OsString};
use std::fs::File;
use std::io::{self, Read};
use std::os::fd::{AsRawFd, FromRawFd, IntoRawFd, OwnedFd, RawFd};
use std::os::unix::ffi::OsStrExt;
use std::path::{Component, Path};

use crate::atomic::unique_tmp_name;

const MAX_TMP_ATTEMPTS: usize = 16;
const FILE_MODE: libc::c_uint = 0o666;
const DIR_MODE: libc::mode_t = 0o777;
/// Özyinelemeli silmede en büyük dizin derinliği (yığın taşmasına karşı).
const MAX_REMOVE_DEPTH: usize = 128;
const DIR_FLAGS: libc::c_int =
    libc::O_RDONLY | libc::O_DIRECTORY | libc::O_NOFOLLOW | libc::O_CLOEXEC;

#[derive(Debug)]
pub(crate) enum SecureError {
    /// Bileşen symlink (veya kök dışı).
    Outside,
    /// Ara bileşen dizin değil.
    NotDirectory,
    /// `CreateNew` / `mkdir` / `rename`: hedef zaten var.
    AlreadyExists,
    /// `rename` / `remove`: kaynak yok.
    NotFound,
    Io(io::Error),
}

impl From<io::Error> for SecureError {
    fn from(e: io::Error) -> Self {
        SecureError::Io(e)
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(crate) enum WriteMode {
    /// Varsa değiştirir (atomik).
    Replace,
    /// Varsa `AlreadyExists`.
    CreateNew,
}

fn cstr(s: &OsStr) -> io::Result<CString> {
    CString::new(s.as_bytes()).map_err(|_| io::Error::from(io::ErrorKind::InvalidInput))
}

fn from_fd(fd: libc::c_int) -> OwnedFd {
    // SAFETY: `fd` az önce başarılı bir open/openat'tan geldi ve burada
    // tek sahibine devrediliyor.
    unsafe { OwnedFd::from_raw_fd(fd) }
}

fn open_root(root: &Path) -> io::Result<OwnedFd> {
    let c = cstr(root.as_os_str())?;
    // SAFETY: `c` geçerli, NUL sonlu bir yol; dönüş değeri aşağıda denetlenir.
    let fd = unsafe {
        libc::open(
            c.as_ptr(),
            libc::O_RDONLY | libc::O_DIRECTORY | libc::O_CLOEXEC,
        )
    };
    if fd < 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(from_fd(fd))
}

// `st_mode` ve `S_IF*` türleri hedefe göre değişir: 32-bit Android'de `libc::mode_t` u16,
// `stat.st_mode` ise u32 (Linux x86_64'te ikisi de u32, macOS'ta ikisi de u16).
// `Into<u32>` her iki genişliği de kabul eder ve cast gerektirmez; böylece
// `clippy::unnecessary_cast` da tetiklenmez.
#[allow(clippy::unnecessary_cast)]
const MODE_IFLNK: u32 = libc::S_IFLNK as u32;
#[allow(clippy::unnecessary_cast)]
const MODE_IFDIR: u32 = libc::S_IFDIR as u32;

/// `st_mode` içindeki dosya türü bitleri (u32).
#[allow(clippy::unnecessary_cast)]
fn mode_kind<T: Into<u32>>(st_mode: T) -> u32 {
    st_mode.into() & (libc::S_IFMT as u32)
}

/// `name` mevcut bir symlink mi? (izlemeden)
fn is_symlink_at(dirfd: RawFd, name: &CString) -> bool {
    // SAFETY: `st` sıfırlanmış, yazılabilir bir stat; `name` NUL sonlu.
    let mut st: libc::stat = unsafe { std::mem::zeroed() };
    let rc = unsafe { libc::fstatat(dirfd, name.as_ptr(), &mut st, libc::AT_SYMLINK_NOFOLLOW) };
    rc == 0 && mode_kind(st.st_mode) == MODE_IFLNK
}

fn exists_at(dirfd: RawFd, name: &CString) -> bool {
    // SAFETY: yukarıdaki ile aynı.
    let mut st: libc::stat = unsafe { std::mem::zeroed() };
    unsafe { libc::fstatat(dirfd, name.as_ptr(), &mut st, libc::AT_SYMLINK_NOFOLLOW) == 0 }
}

fn unlink_at(dirfd: RawFd, name: &CString) {
    // SAFETY: `name` NUL sonlu; hata bilinçli yok sayılır (best-effort temizlik).
    unsafe {
        libc::unlinkat(dirfd, name.as_ptr(), 0);
    }
}

/// Bir alt dizini symlink İZLEMEDEN açar; `create` ise yoksa oluşturur.
fn open_dir_at(dirfd: RawFd, name: &OsStr, create: bool) -> Result<OwnedFd, SecureError> {
    let c = cstr(name)?;
    let open = || unsafe {
        // SAFETY: `c` NUL sonlu; dönüş değeri denetlenir.
        libc::openat(dirfd, c.as_ptr(), DIR_FLAGS)
    };
    let mut fd = open();
    if fd < 0 && create && io::Error::last_os_error().raw_os_error() == Some(libc::ENOENT) {
        // SAFETY: `c` NUL sonlu.
        let rc = unsafe { libc::mkdirat(dirfd, c.as_ptr(), DIR_MODE) };
        if rc < 0 {
            let e = io::Error::last_os_error();
            // Başka süreç araya girip yarattıysa sorun değil: aşağıda yine O_NOFOLLOW ile açılır.
            if e.raw_os_error() != Some(libc::EEXIST) {
                return Err(e.into());
            }
        }
        fd = open();
    }
    if fd >= 0 {
        return Ok(from_fd(fd));
    }
    let e = io::Error::last_os_error();
    match e.raw_os_error() {
        Some(code) if code == libc::ELOOP || code == libc::ENOTDIR => {
            if is_symlink_at(dirfd, &c) {
                Err(SecureError::Outside)
            } else {
                Err(SecureError::NotDirectory)
            }
        }
        _ => Err(e.into()),
    }
}

/// `rel`'in son bileşeni hariç hepsine iner; (ebeveyn fd, son ad) döndürür.
fn open_parent(
    root_fd: &OwnedFd,
    rel: &Path,
    create: bool,
) -> Result<(OwnedFd, OsString), SecureError> {
    let mut names: Vec<&OsStr> = Vec::new();
    for c in rel.components() {
        match c {
            Component::Normal(n) => names.push(n),
            _ => return Err(SecureError::Outside),
        }
    }
    let (last, dirs) = names
        .split_last()
        .ok_or_else(|| SecureError::Io(io::Error::from(io::ErrorKind::InvalidInput)))?;

    let mut owned: Option<OwnedFd> = None;
    let mut raw = root_fd.as_raw_fd();
    for d in dirs {
        let child = open_dir_at(raw, d, create)?;
        raw = child.as_raw_fd();
        owned = Some(child); // önceki fd burada kapanır; `raw` zaten yenisini gösteriyor
    }
    let parent = match owned {
        Some(fd) => fd,
        None => root_fd.try_clone()?,
    };
    Ok((parent, (*last).to_os_string()))
}

#[cfg(test)]
thread_local! {
    /// Yalnız testte: ebeveyn fd'si alındıktan SONRA, tmp açılmadan ÖNCE çalışır.
    /// TOCTOU yarışını deterministik simüle etmek için.
    pub(crate) static AFTER_PARENT_HOOK: std::cell::RefCell<Option<Box<dyn Fn()>>> =
        const { std::cell::RefCell::new(None) };
}

#[cfg(test)]
fn run_hook() {
    AFTER_PARENT_HOOK.with(|h| {
        if let Some(f) = h.borrow().as_ref() {
            f();
        }
    });
}

/// `reader` içeriğini `root/rel` yoluna atomik yazar (ara dizinler oluşturulur).
pub(crate) fn write_from_reader(
    root: &Path,
    rel: &Path,
    reader: &mut dyn Read,
    mode: WriteMode,
) -> Result<(), SecureError> {
    let root_fd = open_root(root)?;
    let (dir, name) = open_parent(&root_fd, rel, true)?;
    #[cfg(test)]
    run_hook();

    let dirfd = dir.as_raw_fd();
    let cname = cstr(&name)?;
    if mode == WriteMode::CreateNew && exists_at(dirfd, &cname) {
        return Err(SecureError::AlreadyExists);
    }

    // tmp: O_EXCL|O_NOFOLLOW → var olan (symlink dâhil) hiçbir şeyi açmaz/izlemez.
    let mut attempts = 0;
    let (tmp, file) = loop {
        let tmp = cstr(OsStr::new(&unique_tmp_name(&name.to_string_lossy())))?;
        // SAFETY: `tmp` NUL sonlu; O_CREAT ile mode argümanı c_uint olarak verilir.
        let fd = unsafe {
            libc::openat(
                dirfd,
                tmp.as_ptr(),
                libc::O_WRONLY | libc::O_CREAT | libc::O_EXCL | libc::O_NOFOLLOW | libc::O_CLOEXEC,
                FILE_MODE,
            )
        };
        if fd >= 0 {
            break (tmp, File::from(from_fd(fd)));
        }
        let e = io::Error::last_os_error();
        if e.kind() == io::ErrorKind::AlreadyExists && attempts < MAX_TMP_ATTEMPTS {
            attempts += 1;
            continue;
        }
        return Err(e.into());
    };

    let copied = (|| -> io::Result<()> {
        let mut w = &file;
        io::copy(reader, &mut w)?;
        file.sync_all()
    })();
    drop(file);
    if let Err(e) = copied {
        unlink_at(dirfd, &tmp);
        return Err(e.into());
    }

    // SAFETY: iki ad da NUL sonlu; aynı doğrulanmış dizin fd'si kullanılır.
    let rc = unsafe { libc::renameat(dirfd, tmp.as_ptr(), dirfd, cname.as_ptr()) };
    if rc < 0 {
        let e = io::Error::last_os_error();
        unlink_at(dirfd, &tmp);
        return Err(e.into());
    }
    Ok(())
}

/// `root/rel` dizinini (ve eksik ebeveynlerini) oluşturur; son bileşen varsa `AlreadyExists`.
pub(crate) fn mkdir(root: &Path, rel: &Path) -> Result<(), SecureError> {
    let root_fd = open_root(root)?;
    let (dir, name) = open_parent(&root_fd, rel, true)?;
    let cname = cstr(&name)?;
    // SAFETY: `cname` NUL sonlu.
    let rc = unsafe { libc::mkdirat(dir.as_raw_fd(), cname.as_ptr(), DIR_MODE) };
    if rc < 0 {
        let e = io::Error::last_os_error();
        return Err(if e.raw_os_error() == Some(libc::EEXIST) {
            SecureError::AlreadyExists
        } else {
            e.into()
        });
    }
    Ok(())
}

/// Dizin girdilerinin adları (`.` ve `..` hariç). `fd` DEĞİŞMEDEN kalır (dup kullanılır).
fn list_dir(dir: &OwnedFd) -> io::Result<Vec<CString>> {
    let raw = dir.try_clone()?.into_raw_fd();
    // SAFETY: `raw` bizim yeni dup'ımız; fdopendir sahipliği devralır (başarısızsa kapatırız).
    let dirp = unsafe { libc::fdopendir(raw) };
    if dirp.is_null() {
        let e = io::Error::last_os_error();
        // SAFETY: fdopendir başarısız → fd hâlâ bizde.
        unsafe { libc::close(raw) };
        return Err(e);
    }
    let mut out = Vec::new();
    loop {
        // SAFETY: `dirp` geçerli; dönen işaretçi bir sonraki readdir/closedir'e dek geçerlidir
        // ve burada hemen kopyalanır. NULL = son (hata ayrımı yapılmaz; kalan girdi
        // varsa son `rmdir` ENOTEMPTY ile görünür kılar).
        let ent = unsafe { libc::readdir(dirp) };
        if ent.is_null() {
            break;
        }
        // SAFETY: d_name NUL sonlu.
        let name = unsafe { CStr::from_ptr((*ent).d_name.as_ptr()) };
        let b = name.to_bytes();
        if b != b"." && b != b".." {
            out.push(name.to_owned());
        }
    }
    // SAFETY: `dirp` geçerli, bir kez kapatılır (dup fd'yi de kapatır).
    unsafe { libc::closedir(dirp) };
    Ok(out)
}

fn is_dir_at(dirfd: RawFd, name: &CString) -> Result<bool, io::Error> {
    // SAFETY: sıfırlanmış stat, NUL sonlu ad.
    let mut st: libc::stat = unsafe { std::mem::zeroed() };
    let rc = unsafe { libc::fstatat(dirfd, name.as_ptr(), &mut st, libc::AT_SYMLINK_NOFOLLOW) };
    if rc < 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(mode_kind(st.st_mode) == MODE_IFDIR)
}

/// `parent/name` dizin ağacını siler. Alt dizinlere symlink İZLEMEDEN iner;
/// ağaçtaki symlink'ler yalnız kendileri silinir (hedefleri korunur).
fn remove_tree(parent: RawFd, name: &CString, depth: usize) -> Result<(), SecureError> {
    if depth > MAX_REMOVE_DEPTH {
        return Err(io::Error::other("dizin ağacı çok derin").into());
    }
    let dfd = open_dir_at(parent, OsStr::from_bytes(name.to_bytes()), false)?;
    for entry in list_dir(&dfd)? {
        let raw = dfd.as_raw_fd();
        if is_dir_at(raw, &entry)? {
            remove_tree(raw, &entry, depth + 1)?;
        } else {
            // SAFETY: `entry` NUL sonlu; aynı doğrulanmış fd.
            if unsafe { libc::unlinkat(raw, entry.as_ptr(), 0) } < 0 {
                return Err(io::Error::last_os_error().into());
            }
        }
    }
    drop(dfd);
    // SAFETY: `name` NUL sonlu.
    if unsafe { libc::unlinkat(parent, name.as_ptr(), libc::AT_REMOVEDIR) } < 0 {
        return Err(io::Error::last_os_error().into());
    }
    Ok(())
}

/// `root/rel` dosyasını/symlink'ini/dizin ağacını siler. Son bileşen symlink ise
/// YALNIZ symlink silinir.
pub(crate) fn remove(root: &Path, rel: &Path) -> Result<(), SecureError> {
    let root_fd = open_root(root)?;
    let (dir, name) = open_parent(&root_fd, rel, false)?;
    #[cfg(test)]
    run_hook();
    let cname = cstr(&name)?;
    let dirfd = dir.as_raw_fd();
    match is_dir_at(dirfd, &cname) {
        Ok(true) => remove_tree(dirfd, &cname, 0),
        Ok(false) => {
            // SAFETY: `cname` NUL sonlu.
            if unsafe { libc::unlinkat(dirfd, cname.as_ptr(), 0) } < 0 {
                return Err(io::Error::last_os_error().into());
            }
            Ok(())
        }
        Err(e) if e.raw_os_error() == Some(libc::ENOENT) => Err(SecureError::NotFound),
        Err(e) => Err(e.into()),
    }
}

/// `from` → `to` (hedef üst dizinleri oluşturulur). Kaynak yoksa `NotFound`,
/// hedef varsa `AlreadyExists`. Her iki ebeveyn de symlink izlenmeden açılır.
pub(crate) fn rename(root: &Path, from: &Path, to: &Path) -> Result<(), SecureError> {
    let root_fd = open_root(root)?;
    let (fdir, fname) = open_parent(&root_fd, from, false)?;
    let (tdir, tname) = open_parent(&root_fd, to, true)?;
    #[cfg(test)]
    run_hook();
    let fc = cstr(&fname)?;
    let tc = cstr(&tname)?;
    if !exists_at(fdir.as_raw_fd(), &fc) {
        return Err(SecureError::NotFound);
    }
    if exists_at(tdir.as_raw_fd(), &tc) {
        return Err(SecureError::AlreadyExists);
    }
    // SAFETY: adlar NUL sonlu; iki fd de doğrulanmış dizinler.
    let rc =
        unsafe { libc::renameat(fdir.as_raw_fd(), fc.as_ptr(), tdir.as_raw_fd(), tc.as_ptr()) };
    if rc < 0 {
        return Err(io::Error::last_os_error().into());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::os::unix::fs::symlink;

    fn write(root: &Path, rel: &str, data: &[u8], mode: WriteMode) -> Result<(), SecureError> {
        write_from_reader(root, Path::new(rel), &mut &data[..], mode)
    }

    fn setup() -> (tempfile::TempDir, std::path::PathBuf) {
        let d = tempfile::tempdir().unwrap();
        let root = fs::canonicalize(d.path()).unwrap();
        (d, root)
    }

    fn tmp_leftovers(dir: &Path) -> usize {
        fs::read_dir(dir)
            .unwrap()
            .filter_map(|e| e.ok())
            .filter(|e| {
                e.file_name()
                    .to_string_lossy()
                    .contains(".mekanzeka-write-")
            })
            .count()
    }

    #[test]
    fn creates_parents_and_replaces() {
        let (_g, root) = setup();
        write(&root, "a/b/c.txt", b"bir", WriteMode::Replace).unwrap();
        write(&root, "a/b/c.txt", b"iki", WriteMode::Replace).unwrap();
        assert_eq!(fs::read(root.join("a/b/c.txt")).unwrap(), b"iki");
        assert_eq!(tmp_leftovers(&root.join("a/b")), 0);
    }

    #[test]
    fn create_new_refuses_existing_file_and_symlink() {
        let (_g, root) = setup();
        write(&root, "f.txt", b"x", WriteMode::CreateNew).unwrap();
        assert!(matches!(
            write(&root, "f.txt", b"y", WriteMode::CreateNew),
            Err(SecureError::AlreadyExists)
        ));
        symlink("f.txt", root.join("l.txt")).unwrap();
        assert!(matches!(
            write(&root, "l.txt", b"y", WriteMode::CreateNew),
            Err(SecureError::AlreadyExists)
        ));
        assert_eq!(fs::read(root.join("f.txt")).unwrap(), b"x");
    }

    #[test]
    fn symlinked_directory_components_are_refused_even_when_pointing_inside() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        fs::create_dir(root.join("real")).unwrap();
        symlink(&outside, root.join("out")).unwrap(); // dışarı
        symlink(root.join("real"), root.join("in")).unwrap(); // içeri (artık da yasak)

        for p in ["out/x.txt", "out/yeni/x.txt", "in/x.txt"] {
            assert!(
                matches!(
                    write(&root, p, b"z", WriteMode::Replace),
                    Err(SecureError::Outside)
                ),
                "{p} reddedilmeliydi"
            );
        }
        assert_eq!(
            fs::read_dir(&outside).unwrap().count(),
            0,
            "dışarıya dosya sızdı"
        );
        assert_eq!(fs::read_dir(root.join("real")).unwrap().count(), 0);
    }

    #[test]
    fn regular_file_as_intermediate_is_not_a_directory() {
        let (_g, root) = setup();
        fs::write(root.join("dosya"), "x").unwrap();
        assert!(matches!(
            write(&root, "dosya/alt.txt", b"z", WriteMode::Replace),
            Err(SecureError::NotDirectory)
        ));
    }

    #[test]
    fn existing_destination_symlink_is_replaced_not_followed() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        fs::write(outside.join("secret"), "DOKUNMA").unwrap();
        symlink(outside.join("secret"), root.join("l.txt")).unwrap();
        write(&root, "l.txt", b"YENI", WriteMode::Replace).unwrap();
        assert_eq!(
            fs::read_to_string(outside.join("secret")).unwrap(),
            "DOKUNMA"
        );
        assert_eq!(fs::read(root.join("l.txt")).unwrap(), b"YENI");
    }

    /// ASIL TOCTOU testi: ebeveyn fd'si alındıktan sonra dizin, dışarı işaret
    /// eden bir symlink ile DEĞİŞTİRİLİR. Yol-tabanlı yazma dışarı yazardı;
    /// fd-göreli yazma orijinal (taşınmış) dizine yazar, dışarıya hiçbir şey sızmaz.
    #[test]
    fn directory_swapped_for_symlink_after_check_cannot_redirect_write() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        fs::create_dir(root.join("d")).unwrap();

        let r = root.clone();
        let o = outside.clone();
        AFTER_PARENT_HOOK.with(|h| {
            *h.borrow_mut() = Some(Box::new(move || {
                fs::rename(r.join("d"), r.join("d_moved")).unwrap();
                symlink(&o, r.join("d")).unwrap();
            }));
        });

        let res = write(&root, "d/yeni.txt", b"VERI", WriteMode::Replace);
        AFTER_PARENT_HOOK.with(|h| *h.borrow_mut() = None);

        assert!(res.is_ok(), "{res:?}");
        assert_eq!(
            fs::read_dir(&outside).unwrap().count(),
            0,
            "yarış dışarıya yazdırdı"
        );
        // Veri, doğrulanmış orijinal dizine (artık d_moved) yazıldı.
        assert_eq!(fs::read(root.join("d_moved/yeni.txt")).unwrap(), b"VERI");
    }

    #[test]
    fn mkdir_creates_chain_and_rejects_existing_and_symlinks() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        mkdir(&root, Path::new("a/b/c")).unwrap();
        assert!(root.join("a/b/c").is_dir());
        assert!(matches!(
            mkdir(&root, Path::new("a/b/c")),
            Err(SecureError::AlreadyExists)
        ));
        symlink(&outside, root.join("l")).unwrap();
        assert!(matches!(
            mkdir(&root, Path::new("l/x")),
            Err(SecureError::Outside)
        ));
        assert_eq!(fs::read_dir(&outside).unwrap().count(), 0);
    }

    #[test]
    fn streams_from_reader_and_rejects_bad_components() {
        let (_g, root) = setup();
        let data = vec![7u8; 300_000];
        write_from_reader(
            &root,
            Path::new("buyuk.bin"),
            &mut &data[..],
            WriteMode::Replace,
        )
        .unwrap();
        assert_eq!(fs::read(root.join("buyuk.bin")).unwrap(), data);
        for bad in ["../x", "/etc/x", ""] {
            assert!(
                write(&root, bad, b"z", WriteMode::Replace).is_err(),
                "{bad:?}"
            );
        }
    }

    // ── Faz 3: remove / rename ──────────────────────────────

    #[test]
    fn remove_file_symlink_and_tree_without_following_inner_links() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        fs::write(outside.join("korunmali.txt"), "ELLEME").unwrap();
        fs::create_dir_all(root.join("t/alt/derin")).unwrap();
        fs::write(root.join("t/alt/derin/f.txt"), "x").unwrap();
        fs::write(root.join("t/a.txt"), "y").unwrap();
        symlink(&outside, root.join("t/alt/dis")).unwrap(); // ağaç içi dışa symlink
        symlink(outside.join("korunmali.txt"), root.join("tek_link")).unwrap();

        remove(&root, Path::new("t")).unwrap();
        assert!(!root.join("t").exists());
        remove(&root, Path::new("tek_link")).unwrap();
        assert!(fs::symlink_metadata(root.join("tek_link")).is_err());
        assert_eq!(
            fs::read_to_string(outside.join("korunmali.txt")).unwrap(),
            "ELLEME",
            "symlink hedefi silindi"
        );
        fs::write(root.join("d.txt"), "z").unwrap();
        remove(&root, Path::new("d.txt")).unwrap();
        assert!(!root.join("d.txt").exists());
    }

    #[test]
    fn remove_missing_is_not_found_and_symlinked_parent_is_refused() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        fs::write(outside.join("v.txt"), "x").unwrap();
        assert!(matches!(
            remove(&root, Path::new("yok.txt")),
            Err(SecureError::NotFound)
        ));
        symlink(&outside, root.join("l")).unwrap();
        assert!(matches!(
            remove(&root, Path::new("l/v.txt")),
            Err(SecureError::Outside)
        ));
        assert!(outside.join("v.txt").exists());
    }

    #[test]
    fn remove_race_dir_swapped_for_symlink_deletes_only_inside() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        fs::create_dir(root.join("d")).unwrap();
        fs::write(root.join("d/victim"), "ic").unwrap();
        fs::write(outside.join("victim"), "DIS").unwrap();

        let (r, o) = (root.clone(), outside.clone());
        AFTER_PARENT_HOOK.with(|h| {
            *h.borrow_mut() = Some(Box::new(move || {
                fs::rename(r.join("d"), r.join("d_moved")).unwrap();
                symlink(&o, r.join("d")).unwrap();
            }));
        });
        let res = remove(&root, Path::new("d/victim"));
        AFTER_PARENT_HOOK.with(|h| *h.borrow_mut() = None);

        assert!(res.is_ok(), "{res:?}");
        assert_eq!(
            fs::read_to_string(outside.join("victim")).unwrap(),
            "DIS",
            "dışarıdaki silindi"
        );
        assert!(!root.join("d_moved/victim").exists());
    }

    #[test]
    fn rename_basic_missing_exists_and_link_itself() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        fs::write(root.join("a.txt"), "A").unwrap();
        rename(&root, Path::new("a.txt"), Path::new("yeni/dizin/b.txt")).unwrap();
        assert_eq!(fs::read(root.join("yeni/dizin/b.txt")).unwrap(), b"A");
        assert!(!root.join("a.txt").exists());

        assert!(matches!(
            rename(&root, Path::new("yok"), Path::new("x")),
            Err(SecureError::NotFound)
        ));
        fs::write(root.join("c.txt"), "C").unwrap();
        assert!(matches!(
            rename(&root, Path::new("c.txt"), Path::new("yeni/dizin/b.txt")),
            Err(SecureError::AlreadyExists)
        ));
        assert_eq!(fs::read(root.join("yeni/dizin/b.txt")).unwrap(), b"A");

        // symlink'in KENDİSİ taşınır, hedefi değil
        fs::write(outside.join("h.txt"), "H").unwrap();
        symlink(outside.join("h.txt"), root.join("lnk")).unwrap();
        rename(&root, Path::new("lnk"), Path::new("lnk2")).unwrap();
        assert!(fs::symlink_metadata(root.join("lnk2"))
            .unwrap()
            .file_type()
            .is_symlink());
        assert!(outside.join("h.txt").exists());
    }

    #[test]
    fn rename_refuses_symlinked_parents_on_both_sides() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        fs::write(root.join("a.txt"), "A").unwrap();
        fs::write(outside.join("o.txt"), "O").unwrap();
        symlink(&outside, root.join("l")).unwrap();
        assert!(matches!(
            rename(&root, Path::new("l/o.txt"), Path::new("x")),
            Err(SecureError::Outside)
        ));
        assert!(matches!(
            rename(&root, Path::new("a.txt"), Path::new("l/a.txt")),
            Err(SecureError::Outside)
        ));
        assert!(root.join("a.txt").exists());
        assert!(outside.join("o.txt").exists());
        assert!(!outside.join("a.txt").exists());
    }

    #[test]
    fn rename_race_cannot_move_files_outside() {
        let (_g, root) = setup();
        let (_og, outside) = setup();
        fs::create_dir(root.join("d")).unwrap();
        fs::write(root.join("d/a"), "A").unwrap();

        let (r, o) = (root.clone(), outside.clone());
        AFTER_PARENT_HOOK.with(|h| {
            *h.borrow_mut() = Some(Box::new(move || {
                fs::rename(r.join("d"), r.join("d_moved")).unwrap();
                symlink(&o, r.join("d")).unwrap();
            }));
        });
        let res = rename(&root, Path::new("d/a"), Path::new("d/b"));
        AFTER_PARENT_HOOK.with(|h| *h.borrow_mut() = None);

        assert!(res.is_ok(), "{res:?}");
        assert_eq!(
            fs::read_dir(&outside).unwrap().count(),
            0,
            "dışarıya dosya taşındı"
        );
        assert!(root.join("d_moved/b").exists());
    }

    #[test]
    fn rename_directory_into_itself_fails() {
        let (_g, root) = setup();
        fs::create_dir(root.join("a")).unwrap();
        assert!(rename(&root, Path::new("a"), Path::new("a/b/c")).is_err());
        assert!(root.join("a").is_dir());
    }
}
