//! Safe git integration: status, diff, stage/commit, worktree, blame, log.
//!
//! İki arka uç: `git` programı (arındırılmış ortam) veya gömülü libgit2
//! (`libgit2` özelliği; süreç başlatmaz). Bkz. [`backend`].

mod backend;
mod blame;
mod diff;
#[cfg(feature = "libgit2")]
mod libgit;
mod log;
mod stage;
mod status;
mod worktree;

pub use backend::{cli_available, default_backend, CliGit, GitBackend, GitCapabilities};
pub use blame::blame;
pub use diff::diff;
pub use log::log;
pub use stage::{commit, stage, unstage};
pub use status::status;
pub use worktree::{worktree_add, worktree_list, worktree_remove};

use crate::error::{Result, WorkspaceError};
use std::path::Path;
use std::process::Command;

pub(crate) fn git(root: &Path) -> Command {
    let mut c = Command::new("git");
    c.current_dir(root).env_clear();
    for key in ["PATH", "LANG", "TMPDIR"] {
        if let Ok(v) = std::env::var(key) {
            c.env(key, v);
        }
    }
    c.env("GIT_CONFIG_NOSYSTEM", "1")
        .env("GIT_OPTIONAL_LOCKS", "0")
        .env("GIT_TERMINAL_PROMPT", "0")
        .args([
            "-c",
            "core.fsmonitor=false",
            "-c",
            "core.hooksPath=/dev/null",
            "-c",
            "core.pager=cat",
        ]);
    c
}

pub(crate) fn run(mut c: Command) -> Result<std::process::Output> {
    c.output().map_err(|e| {
        if matches!(
            e.kind(),
            std::io::ErrorKind::NotFound | std::io::ErrorKind::PermissionDenied
        ) {
            WorkspaceError::Git(
                "git programı bulunamadı veya çalıştırılamıyor. Bu cihazda gömülü git \
                 gerekir: uygulamayı `embedded-git` özelliğiyle derleyin."
                    .into(),
            )
        } else {
            WorkspaceError::Io(e)
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn git_command_has_scrubbed_environment_and_safe_overrides() {
        std::env::set_var("MEKANZEKA_TEST_SECRET_API_KEY", "sirr");
        let c = git(Path::new("."));
        let envs: Vec<_> = c.get_envs().collect();
        assert!(!envs
            .iter()
            .any(|(k, _)| k.to_string_lossy().contains("SECRET")));
        assert!(!envs.iter().any(|(k, _)| *k == "HOME"));
        let args: Vec<String> = c
            .get_args()
            .map(|a| a.to_string_lossy().into_owned())
            .collect();
        assert!(args.contains(&"core.fsmonitor=false".to_string()));
        assert!(args.contains(&"core.hooksPath=/dev/null".to_string()));
    }
}
