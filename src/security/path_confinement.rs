// ============================================================
// src/security/path_confinement.rs
//
// B9: Terminal komutlarının YOL argümanlarını workspace köküne hapseder.
//
// Shell yok → argümanlar programa düz metin olarak gider; yani bir yol
// argümanını (`/etc/passwd`, `../../x`, `link/içeri`) biz görebiliriz.
// Bu modül, yol gibi görünen her argümanı workspace köküne göre çözer ve
// kökün DIŞINA çıkıyorsa reddeder. Çözümleme bileşen bileşen yürünür:
// her sembolik bağ gerçek hedefine çevrilir ve hedef kök içinde kalmalı
// (`link/../x` gibi sözdizimsel kaçışlar da yakalanır).
//
// ── TOCTOU (Time-of-Check to Time-of-Use) ────────────────────
//
// Kontrol anı ile çekirdeğin `open`/`creat` anı arasında dosya sistemi
// değişebilir. Bu modül yol *string*'ini denetler; process çalışınca
// kernel yolu yeniden çözer.
//
// Pencere A — Governor assess → (onay bekleme) → invoke:
//   Mitigasyon: `TerminalAgentTool::invoke` başında confinement yeniden
//   çalışır. Onay sırasında eklenen dışarı symlink reddedilir.
//
// Pencere B — invoke içi check → session create → Execute:
//   Mitigasyon: Execute hemen öncesi ikinci re-check (daraltılmış pencere).
//   Hâlâ µs–ms aralığında yarış mümkün.
//
// Pencere C — check sonrası final bileşen (henüz yokken) yaratma:
//   Örn. `touch yeni` → check OK (yok) → rakip `yeni` → /etc symlink
//   yaratır → touch dışarı yazar. Saf userspace string check bunu
//   kapatamaz; `openat(dirfd, O_NOFOLLOW)` / workspace dirfd gerekir
//   (mekanzeka-terminal / OS sandbox).
//
// Pencere D — çoklu agent aynı workspace:
//   Bir agent symlink kurarken diğeri check→use arasındaysa kaçış olur.
//   Host tercihen aynı kökte FS mutasyonlarını serileştirmeli.
//
// Bu katman: yanlışlıkla/kasıtlı *argüman* kaçışına karşı savunma.
// Tam hapis = chroot / namespace / Android sandbox / O_NOFOLLOW openat.
//
// Diğer sınırlar:
//   - Yalnız ARGÜMANLAR; program kendi başına ağ/config ile dışarı açabilir.
//   - `-I/yol` yapışık kısa bayrak değerleri denetlenmez; `--output=/yol` denetlenir.
// ============================================================

use std::path::{Component, Path, PathBuf};

/// Dosya açmayan, argümanı yalnızca yazdıran/okuyan programlar: `echo /etc`
/// zararsızdır, yol denetimi yanlış-pozitif üretmesin.
const NO_FILE_PROGRAMS: &[&str] = &["echo", "date", "uname", "whoami", "pwd"];

/// `git commit -m "fix a/b"` gibi serbest metin alan bayraklar.
const MESSAGE_FLAGS: &[&str] = &["-m", "--message"];

fn outside(arg: &str) -> String {
    format!(
        "'{arg}' çalışma alanının dışına çıkıyor — komutlar yalnızca workspace içindeki \
         yolları kullanabilir (göreli yol kullan, örn. notlar/a.txt)"
    )
}

fn looks_like_path(s: &str) -> bool {
    s == ".." || s == "." || s.starts_with('~') || s.contains('/')
}

/// `path`'i çözer; kök dışına çıkıyorsa `Err`. GÖRELİ yollar `base` (kanonik,
/// kökün içinde — kalıcı shell'de oturumun şimdiki dizini) üzerinden çözülür;
/// mutlak yollar kökten.
fn resolve_inside(
    root: &Path,
    canonical_root: &Path,
    base: &Path,
    path: &str,
) -> Result<PathBuf, String> {
    if path.starts_with('~') {
        return Err(format!(
            "'{path}' ev dizinine işaret edebilir — workspace içi göreli yol kullan"
        ));
    }
    let p = Path::new(path);
    let relative: PathBuf = if p.is_absolute() {
        p.strip_prefix(root)
            .or_else(|_| p.strip_prefix(canonical_root))
            .map(|r| r.to_path_buf())
            .map_err(|_| outside(path))?
    } else {
        p.to_path_buf()
    };

    let mut cur = if p.is_absolute() {
        canonical_root.to_path_buf()
    } else {
        base.to_path_buf()
    };
    for comp in relative.components() {
        match comp {
            Component::CurDir => {}
            Component::ParentDir => {
                if !cur.pop() || !cur.starts_with(canonical_root) {
                    return Err(outside(path));
                }
            }
            Component::Normal(name) => {
                cur.push(name);
                if let Ok(meta) = std::fs::symlink_metadata(&cur)
                    && meta.file_type().is_symlink()
                {
                    // Kırık/okunamayan bağ: hedefi bilinmez → reddet.
                    cur = std::fs::canonicalize(&cur).map_err(|_| outside(path))?;
                    if !cur.starts_with(canonical_root) {
                        return Err(outside(path));
                    }
                }
            }
            // Göreli yolda olmaması gerekir (mutlak yol yukarıda soyuldu).
            Component::RootDir | Component::Prefix(_) => return Err(outside(path)),
        }
    }
    Ok(cur)
}

/// Terminal çağrısının (`arguments[0]` = program) yol argümanlarını denetler.
/// Göreli yollar kökten çözülür (tek-seferlik Execute: cwd = kök).
pub fn check_arguments(root: &Path, arguments: &[String]) -> Result<(), String> {
    check_arguments_in(root, root, arguments)
}

/// Kanonik kök (yoksa verilen yol).
fn canon(root: &Path) -> PathBuf {
    std::fs::canonicalize(root).unwrap_or_else(|_| root.to_path_buf())
}

/// Kalıcı shell: göreli yollar oturumun GERÇEK şimdiki dizini `cwd`'ye göre çözülür.
/// (`cd alt` sonrası `alt/` içindeki dışarı işaret eden bir symlink, kökten
/// çözümlemede görünmezdi.) `cwd` kökün içinde olmalı; değilse reddedilir.
pub fn check_arguments_in(root: &Path, cwd: &Path, arguments: &[String]) -> Result<(), String> {
    let Some(program) = arguments.first() else {
        return Ok(());
    };
    let canonical_root = canon(root);
    let base = canon(cwd);
    if !base.starts_with(&canonical_root) {
        return Err("oturum dizini çalışma alanının dışında".to_string());
    }

    // Yol içeren program (./betik, /bin/ls) da kök içinde olmalı.
    if looks_like_path(program) {
        resolve_inside(root, &canonical_root, &base, program)?;
    }
    if NO_FILE_PROGRAMS.contains(&program.as_str()) {
        return Ok(());
    }

    let is_git = program == "git";
    let mut skip_next = false;
    for arg in &arguments[1..] {
        if skip_next {
            skip_next = false;
            continue;
        }
        if is_git && MESSAGE_FLAGS.contains(&arg.as_str()) {
            skip_next = true; // sonraki argüman commit mesajı (serbest metin)
            continue;
        }
        let candidate: &str = if arg.starts_with('-') {
            // `--output=/yol` → '=' sonrası değer denetlenir; çıplak bayrak değil.
            match arg.find('=') {
                Some(i) => &arg[i + 1..],
                None => continue,
            }
        } else {
            arg.as_str()
        };
        // Çıplak isimler de çözülür: workspace içindeki `kacis` adlı bir symlink
        // dışarı işaret ediyorsa `touch kacis` dışarıda dosya yaratırdı.
        if !candidate.is_empty() {
            resolve_inside(root, &canonical_root, &base, candidate)?;
        }
    }
    Ok(())
}

/// `cd` hedefini çözer: kökün içinde, VAR olan bir DİZİN olmalı. Döner: kanonik yol.
/// `arg` boşsa kök. Seçenekler (`-`, `-P`…) çağıran tarafından reddedilir.
pub fn resolve_dir(root: &Path, cwd: &Path, arg: &str) -> Result<PathBuf, String> {
    let canonical_root = canon(root);
    let base = canon(cwd);
    if !base.starts_with(&canonical_root) {
        return Err("oturum dizini çalışma alanının dışında".to_string());
    }
    if arg.is_empty() {
        return Ok(canonical_root);
    }
    let resolved = resolve_inside(root, &canonical_root, &base, arg)?;
    let real = std::fs::canonicalize(&resolved).map_err(|_| format!("dizin yok: '{arg}'"))?;
    if !real.starts_with(&canonical_root) {
        return Err(outside(arg));
    }
    if !real.is_dir() {
        return Err(format!("'{arg}' bir dizin değil"));
    }
    Ok(real)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn a(x: &[&str]) -> Vec<String> {
        x.iter().map(|s| s.to_string()).collect()
    }

    fn temp_ws() -> PathBuf {
        let d = std::env::temp_dir().join(format!("aeth_conf_{}", uuid::Uuid::new_v4()));
        std::fs::create_dir_all(d.join("alt")).unwrap();
        d
    }

    #[test]
    fn plain_and_relative_paths_inside_are_ok() {
        let ws = temp_ws();
        for cmd in [
            a(&["ls"]),
            a(&["ls", "-la"]),
            a(&["touch", "a.txt"]),
            a(&["cat", "alt/b.txt"]),
            a(&["cat", "./alt/../a.txt"]),
            a(&["ls", "."]),
            a(&["git", "log", "--oneline"]),
        ] {
            assert!(check_arguments(&ws, &cmd).is_ok(), "{cmd:?}");
        }
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[test]
    fn absolute_paths_outside_and_parent_escapes_are_rejected() {
        let ws = temp_ws();
        for cmd in [
            a(&["cat", "/etc/passwd"]),
            a(&["ls", "/"]),
            a(&["cat", "../x"]),
            a(&["cat", "alt/../../x"]),
            a(&["ls", ".."]),
            a(&["cat", "~/.ssh/id_rsa"]),
            a(&["cat", "~"]),
            a(&["/bin/ls"]),
        ] {
            assert!(
                check_arguments(&ws, &cmd).is_err(),
                "{cmd:?} reddedilmeliydi"
            );
        }
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[test]
    fn absolute_path_inside_workspace_is_ok() {
        let ws = temp_ws();
        let inside = ws.join("alt").join("c.txt").display().to_string();
        assert!(check_arguments(&ws, &a(&["cat", &inside])).is_ok());
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[test]
    fn flag_values_after_equals_are_checked_but_bare_flags_are_not() {
        let ws = temp_ws();
        assert!(check_arguments(&ws, &a(&["git", "diff", "--output=/tmp/x"])).is_err());
        assert!(check_arguments(&ws, &a(&["git", "diff", "--output=alt/x"])).is_ok());
        assert!(check_arguments(&ws, &a(&["ls", "-la", "--color=auto"])).is_ok());
        assert!(check_arguments(&ws, &a(&["git", "status", "--short"])).is_ok());
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[test]
    fn echo_and_git_message_are_free_text() {
        let ws = temp_ws();
        assert!(check_arguments(&ws, &a(&["echo", "/etc/passwd"])).is_ok());
        assert!(
            check_arguments(&ws, &a(&["git", "commit", "-m", "/etc ve ../x düzeltildi"])).is_ok()
        );
        assert!(check_arguments(&ws, &a(&["git", "commit", "--message", "a/b"])).is_ok());
        // ama -m'den sonraki SONRAKİ argüman yine denetlenir
        assert!(check_arguments(&ws, &a(&["git", "commit", "-m", "x", "/etc/passwd"])).is_err());
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[cfg(unix)]
    #[test]
    fn symlink_escaping_the_workspace_is_rejected() {
        let ws = temp_ws();
        let outside_dir = std::env::temp_dir().join(format!("aeth_out_{}", uuid::Uuid::new_v4()));
        std::fs::create_dir_all(&outside_dir).unwrap();
        std::os::unix::fs::symlink(&outside_dir, ws.join("kacis")).unwrap();
        std::os::unix::fs::symlink(&outside_dir, ws.join("alt").join("kacis2")).unwrap();
        // kırık bağ (yazma ile dışarıda dosya yaratabilirdi)
        std::os::unix::fs::symlink(outside_dir.join("yok"), ws.join("kirik")).unwrap();

        for cmd in [
            a(&["cat", "kacis/x"]),
            a(&["cat", "alt/kacis2/x"]),
            a(&["touch", "kacis"]),
            a(&["cat", "kacis"]),
            a(&["touch", "kirik"]),
            // link/.. sözdizimsel olarak içeride görünür ama gerçekte dışarı çıkar
            a(&["cat", "kacis/../a.txt"]),
        ] {
            assert!(
                check_arguments(&ws, &cmd).is_err(),
                "{cmd:?} reddedilmeliydi"
            );
        }
        let _ = std::fs::remove_dir_all(&ws);
        let _ = std::fs::remove_dir_all(&outside_dir);
    }

    /// `cd alt` sonrası: göreli yol OTURUM dizinine göre çözülür. `alt/kacis` dışarı
    /// işaret eder; kökten bakınca `kacis` yok (geçerdi), alt dizinden bakınca reddedilir.
    #[cfg(unix)]
    #[test]
    fn relative_paths_resolve_against_session_cwd_so_nested_symlinks_are_caught() {
        let ws = temp_ws();
        let outside_dir = std::env::temp_dir().join(format!("aeth_out_{}", uuid::Uuid::new_v4()));
        std::fs::create_dir_all(&outside_dir).unwrap();
        std::os::unix::fs::symlink(&outside_dir, ws.join("alt").join("kacis")).unwrap();
        let alt = ws.join("alt");

        // Kökten: `kacis` diye bir şey yok → eski davranış GEÇERDİ (açık).
        assert!(check_arguments(&ws, &a(&["cat", "kacis/x"])).is_ok());
        // Oturum alt/ içindeyken aynı komut reddedilmeli.
        assert!(check_arguments_in(&ws, &alt, &a(&["cat", "kacis/x"])).is_err());
        assert!(check_arguments_in(&ws, &alt, &a(&["touch", "kacis"])).is_err());
        // Alt dizinde `..` kökte kalır; kökün üstüne çıkamaz.
        assert!(check_arguments_in(&ws, &alt, &a(&["cat", "../a.txt"])).is_ok());
        assert!(check_arguments_in(&ws, &alt, &a(&["cat", "../../x"])).is_err());
        // cwd kökün dışındaysa hiçbir şey geçmez.
        assert!(check_arguments_in(&ws, &outside_dir, &a(&["ls"])).is_err());
        let _ = std::fs::remove_dir_all(&ws);
        let _ = std::fs::remove_dir_all(&outside_dir);
    }

    #[test]
    fn resolve_dir_accepts_only_existing_directories_inside_the_root() {
        let ws = temp_ws();
        std::fs::create_dir_all(ws.join("alt").join("ic")).unwrap();
        std::fs::write(ws.join("dosya.txt"), "x").unwrap();
        let root = std::fs::canonicalize(&ws).unwrap();
        let alt = root.join("alt");

        assert_eq!(resolve_dir(&ws, &ws, "").unwrap(), root);
        assert_eq!(resolve_dir(&ws, &ws, "alt").unwrap(), alt);
        assert_eq!(resolve_dir(&ws, &alt, "ic").unwrap(), alt.join("ic"));
        assert_eq!(resolve_dir(&ws, &alt, "..").unwrap(), root);
        assert_eq!(resolve_dir(&ws, &alt, "./ic/..").unwrap(), alt);
        for bad in ["yok", "dosya.txt", "..", "/etc", "~", "alt/../.."] {
            assert!(resolve_dir(&ws, &ws, bad).is_err(), "{bad}");
        }
        // alt içindeyken kökün üstüne çıkış.
        assert!(resolve_dir(&ws, &alt, "../..").is_err());
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[cfg(unix)]
    #[test]
    fn resolve_dir_rejects_symlink_to_outside_dir() {
        let ws = temp_ws();
        let outside_dir = std::env::temp_dir().join(format!("aeth_out_{}", uuid::Uuid::new_v4()));
        std::fs::create_dir_all(&outside_dir).unwrap();
        std::os::unix::fs::symlink(&outside_dir, ws.join("kacis")).unwrap();
        assert!(resolve_dir(&ws, &ws, "kacis").is_err());
        let _ = std::fs::remove_dir_all(&ws);
        let _ = std::fs::remove_dir_all(&outside_dir);
    }

    #[cfg(unix)]
    #[test]
    fn symlink_pointing_inside_the_workspace_is_ok() {
        let ws = temp_ws();
        std::os::unix::fs::symlink(ws.join("alt"), ws.join("kisayol")).unwrap();
        assert!(check_arguments(&ws, &a(&["ls", "kisayol/x"])).is_ok());
        let _ = std::fs::remove_dir_all(&ws);
    }
}
