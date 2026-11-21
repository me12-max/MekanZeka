//! Git arka uç soyutlaması.
//!
//! İki uygulama vardır:
//!   * [`CliGit`]      — sistemdeki `git` programını arındırılmış ortamda çalıştırır
//!     (masaüstü / Termux / sunucu).
//!   * `Libgit2Git`    — gömülü libgit2 (`libgit2` özelliği). Süreç başlatmaz;
//!     Android (Play), iOS ve `git` kurulu olmayan her yerde çalışır.
//!
//! Seçim [`default_backend`] ile yapılır: Android/iOS hedeflerinde ve `git`
//! bulunamadığında gömülü motor, aksi halde CLI kullanılır.
//! `MEKANZEKA_GIT_BACKEND=cli|libgit2` ortam değişkeni seçimi zorlar (test/hata ayıklama).

use crate::error::Result;
use crate::models::{GitBlameLine, GitCommit, GitDiff, GitStatus, GitWorktree};
use std::path::Path;
use std::sync::{Arc, OnceLock};

/// Arka ucun neleri desteklediği; UI/agent buna göre eylemleri açar/kapatır.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct GitCapabilities {
    /// Dış süreç (`git` programı) başlatır mı?
    pub spawns_process: bool,
    /// `git worktree` işlemleri.
    pub worktrees: bool,
}

pub trait GitBackend: Send + Sync {
    fn name(&self) -> &'static str;
    fn capabilities(&self) -> GitCapabilities;

    /// Dizinde yeni bir depo başlat (`git init`).
    fn init(&self, _root: &Path) -> Result<()> {
        Err(crate::error::WorkspaceError::Git(
            "git init bu arka uçta desteklenmiyor.".into(),
        ))
    }

    fn status(&self, root: &Path) -> Result<GitStatus>;
    fn diff(&self, root: &Path, staged: bool, path: Option<&str>) -> Result<GitDiff>;
    fn stage(&self, root: &Path, path: &str) -> Result<()>;
    fn unstage(&self, root: &Path, path: &str) -> Result<()>;
    fn commit(&self, root: &Path, message: &str) -> Result<()>;
    fn log(&self, root: &Path, max: u32, path: Option<&str>) -> Result<Vec<GitCommit>>;
    fn blame(
        &self,
        root: &Path,
        path: &str,
        start_line: Option<u32>,
        end_line: Option<u32>,
    ) -> Result<Vec<GitBlameLine>>;
    fn worktree_list(&self, root: &Path) -> Result<Vec<GitWorktree>>;
    fn worktree_add(
        &self,
        root: &Path,
        path: &Path,
        branch: Option<&str>,
        create_branch: bool,
    ) -> Result<GitWorktree>;
    fn worktree_remove(&self, root: &Path, path: &Path, force: bool) -> Result<()>;
}

/// `git` programını çalıştıran arka uç (mevcut davranış).
#[derive(Debug, Default, Clone, Copy)]
pub struct CliGit;

impl GitBackend for CliGit {
    fn name(&self) -> &'static str {
        "cli"
    }
    fn capabilities(&self) -> GitCapabilities {
        GitCapabilities {
            spawns_process: true,
            worktrees: true,
        }
    }
    fn init(&self, root: &Path) -> Result<()> {
        let mut c = super::git(root);
        c.args(["init", "-q"]);
        let out = super::run(c)?;
        if out.status.success() {
            Ok(())
        } else {
            Err(crate::error::WorkspaceError::Git(
                String::from_utf8_lossy(&out.stderr).trim().to_string(),
            ))
        }
    }

    fn status(&self, root: &Path) -> Result<GitStatus> {
        super::status(root)
    }
    fn diff(&self, root: &Path, staged: bool, path: Option<&str>) -> Result<GitDiff> {
        super::diff(root, staged, path)
    }
    fn stage(&self, root: &Path, path: &str) -> Result<()> {
        super::stage(root, path)
    }
    fn unstage(&self, root: &Path, path: &str) -> Result<()> {
        super::unstage(root, path)
    }
    fn commit(&self, root: &Path, message: &str) -> Result<()> {
        super::commit(root, message)
    }
    fn log(&self, root: &Path, max: u32, path: Option<&str>) -> Result<Vec<GitCommit>> {
        super::log(root, max, path)
    }
    fn blame(
        &self,
        root: &Path,
        path: &str,
        start_line: Option<u32>,
        end_line: Option<u32>,
    ) -> Result<Vec<GitBlameLine>> {
        super::blame(root, path, start_line, end_line)
    }
    fn worktree_list(&self, root: &Path) -> Result<Vec<GitWorktree>> {
        super::worktree_list(root)
    }
    fn worktree_add(
        &self,
        root: &Path,
        path: &Path,
        branch: Option<&str>,
        create_branch: bool,
    ) -> Result<GitWorktree> {
        super::worktree_add(root, path, branch, create_branch)
    }
    fn worktree_remove(&self, root: &Path, path: &Path, force: bool) -> Result<()> {
        super::worktree_remove(root, path, force)
    }
}

/// Sistemde çalışan bir `git` programı var mı? (sonuç önbelleğe alınır)
pub fn cli_available() -> bool {
    static AVAILABLE: OnceLock<bool> = OnceLock::new();
    *AVAILABLE.get_or_init(|| {
        std::process::Command::new("git")
            .arg("--version")
            .output()
            .map(|o| o.status.success())
            .unwrap_or(false)
    })
}

/// Ortama uygun arka ucu seç (bkz. modül belgesi).
pub fn default_backend() -> Arc<dyn GitBackend> {
    select_backend(std::env::var("MEKANZEKA_GIT_BACKEND").ok().as_deref())
}

pub(crate) fn select_backend(forced: Option<&str>) -> Arc<dyn GitBackend> {
    #[cfg(feature = "libgit2")]
    {
        match forced {
            Some("cli") => return Arc::new(CliGit),
            Some("libgit2") => return Arc::new(super::libgit::Libgit2Git),
            _ => {}
        }
        // Mağaza hedeflerinde süreç başlatmak ya imkânsız (iOS) ya da politika
        // riski (Android); `git` yoksa da gömülü motora düş.
        if cfg!(any(target_os = "android", target_os = "ios")) || !cli_available() {
            return Arc::new(super::libgit::Libgit2Git);
        }
    }
    #[cfg(not(feature = "libgit2"))]
    let _ = forced;
    Arc::new(CliGit)
}

#[cfg(feature = "libgit2")]
pub(crate) fn unsupported(what: &str) -> crate::error::WorkspaceError {
    crate::error::WorkspaceError::Git(format!("{what} gömülü git motorunda desteklenmiyor."))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cli_backend_reports_process_capability() {
        let b = CliGit;
        assert_eq!(b.name(), "cli");
        assert!(b.capabilities().spawns_process);
    }

    #[test]
    fn cli_init_creates_a_repository() {
        if !cli_available() {
            return;
        }
        let dir = tempfile::tempdir().unwrap();
        CliGit.init(dir.path()).unwrap();
        assert!(dir.path().join(".git").is_dir());
        assert!(CliGit.status(dir.path()).unwrap().is_git_repo);
    }

    #[test]
    fn forced_cli_selection_works() {
        assert_eq!(select_backend(Some("cli")).name(), "cli");
    }

    #[cfg(feature = "libgit2")]
    #[test]
    fn forced_libgit2_selection_never_spawns() {
        let b = select_backend(Some("libgit2"));
        assert_eq!(b.name(), "libgit2");
        assert!(!b.capabilities().spawns_process);
    }
}
