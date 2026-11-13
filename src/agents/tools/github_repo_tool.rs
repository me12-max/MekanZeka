// ============================================================
// src/agents/tools/github_repo_tool.rs
//
// GitHub repo içeriğini okuma (capability: GithubAccess, düşük risk):
//   gh_repo_ls  — repo dizinini listeler
//   gh_file_get — repo dosyasını çalışma alanına indirir
// "log oku → dosyayı çek → düzelt → gh_file_push" döngüsünün okuma tarafı.
// Repo ayardan gelir. İndirme yalnızca çalışma alanına yazar ve var olan
// bir dosyanın üzerine YAZMAZ.
// ============================================================

use std::path::{Component, Path, PathBuf};

use async_trait::async_trait;

use crate::github::{self, util};
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;

const MAX_BYTES: u64 = 512 * 1024;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum GithubRepoToolKind {
    Ls,
    Get,
}

impl GithubRepoToolKind {
    pub const ALL: [GithubRepoToolKind; 2] = [GithubRepoToolKind::Ls, GithubRepoToolKind::Get];

    fn tool_name(self) -> &'static str {
        match self {
            GithubRepoToolKind::Ls => "gh_repo_ls",
            GithubRepoToolKind::Get => "gh_file_get",
        }
    }
}

pub struct GithubRepoTool {
    kind: GithubRepoToolKind,
    workspace_dir: PathBuf,
}

impl GithubRepoTool {
    pub fn new(kind: GithubRepoToolKind, workspace_dir: impl Into<PathBuf>) -> Self {
        Self {
            kind,
            workspace_dir: workspace_dir.into(),
        }
    }
}

fn arg(arguments: &[String], i: usize) -> &str {
    arguments.get(i).map(|s| s.trim()).unwrap_or("")
}

fn opt(arguments: &[String], i: usize) -> Option<&str> {
    Some(arg(arguments, i)).filter(|s| !s.is_empty())
}

fn is_safe_relative(path: &str) -> bool {
    let p = Path::new(path);
    !path.is_empty()
        && !p.is_absolute()
        && p.components()
            .all(|c| matches!(c, Component::Normal(_) | Component::CurDir))
}

fn validate(kind: GithubRepoToolKind, a: &[String]) -> Result<(), String> {
    match kind {
        GithubRepoToolKind::Ls => {
            if let Some(d) = opt(a, 0)
                && !util::valid_repo_path_read(d)
            {
                return Err(format!("geçersiz dizin '{d}'"));
            }
            if let Some(b) = opt(a, 1)
                && !util::valid_branch(b)
            {
                return Err(format!("geçersiz dal '{b}'"));
            }
        }
        GithubRepoToolKind::Get => {
            let p = arg(a, 0);
            if !util::valid_repo_path_read(p) {
                return Err(format!("geçersiz repo yolu '{p}'"));
            }
            if let Some(b) = opt(a, 1)
                && !util::valid_branch(b)
            {
                return Err(format!("geçersiz dal '{b}'"));
            }
            let local = opt(a, 2).unwrap_or(p);
            if !is_safe_relative(local) {
                return Err(format!(
                    "yerel yol çalışma alanı içinde göreli olmalı: '{local}'"
                ));
            }
        }
    }
    Ok(())
}

#[async_trait]
impl AgentTool for GithubRepoTool {
    fn name(&self) -> &'static str {
        self.kind.tool_name()
    }

    fn description(&self) -> &'static str {
        match self.kind {
            GithubRepoToolKind::Ls => {
                "GitHub reposundaki dizini listeler (git gerekmez). Argümanlar: [(ops.) dizin, boşsa kök, (ops.) dal, boşsa varsayılan dal]."
            }
            GithubRepoToolKind::Get => {
                "GitHub reposundaki dosyayı çalışma alanına indirir (git gerekmez; var olan dosyanın üzerine yazmaz, en çok 512 KB). Argümanlar: [repo_yolu, (ops.) dal, (ops.) yerel_yol=repo_yolu]. Düzeltmeden sonra gh_file_push ile commit'le."
            }
        }
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(AgentCapability::GithubAccess)
    }

    fn risk_level(&self) -> RiskLevel {
        RiskLevel::Low
    }

    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        match validate(self.kind, arguments) {
            Ok(()) => Some(CallVerdict::Allow),
            Err(e) => Some(CallVerdict::Deny {
                reason: format!("{}: {e}", self.kind.tool_name()),
            }),
        }
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        validate(self.kind, &arguments).map_err(|e| format!("{}: {e}", self.kind.tool_name()))?;
        let cfg = github::config()?;
        match self.kind {
            GithubRepoToolKind::Ls => {
                let dir = arg(&arguments, 0);
                match github::client::list_dir(&cfg, dir, opt(&arguments, 1)).await {
                    Err(e) if !dir.is_empty() => {
                        Err(github::extras::hint_404(&cfg, e, None, Some(dir)).await)
                    }
                    other => other,
                }
            }
            GithubRepoToolKind::Get => {
                let repo_path = arg(&arguments, 0);
                let local = opt(&arguments, 2).unwrap_or(repo_path);
                let root = std::fs::canonicalize(&self.workspace_dir)
                    .map_err(|e| format!("çalışma alanı bulunamadı: {e}"))?;
                let target = root.join(local);
                if target.exists() {
                    return Err(format!(
                        "'{local}' zaten var; başka bir yerel_yol ver (üzerine yazılmaz)"
                    ));
                }
                let bytes = match github::client::get_file_bytes(
                    &cfg,
                    repo_path,
                    opt(&arguments, 1),
                    MAX_BYTES,
                )
                .await
                {
                    Ok(b) => b,
                    Err(e) => {
                        return Err(github::extras::hint_404(&cfg, e, None, Some(repo_path)).await);
                    }
                };
                if let Some(parent) = target.parent() {
                    std::fs::create_dir_all(parent)
                        .map_err(|e| format!("dizin oluşturulamadı: {e}"))?;
                    // Symlink ile kök dışına kaçışı engelle.
                    let real = std::fs::canonicalize(parent)
                        .map_err(|e| format!("dizin doğrulanamadı: {e}"))?;
                    if !real.starts_with(&root) {
                        return Err("yerel yol çalışma alanı dışına çıkıyor".into());
                    }
                }
                std::fs::write(&target, &bytes).map_err(|e| format!("yazılamadı: {e}"))?;
                Ok(format!("{repo_path} → {local} ({} bayt)", bytes.len()))
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn v(items: &[&str]) -> Vec<String> {
        items.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn metadata() {
        for k in GithubRepoToolKind::ALL {
            let t = GithubRepoTool::new(k, "/tmp");
            assert!(t.name().starts_with("gh_"));
            assert_eq!(t.risk_level(), RiskLevel::Low);
            assert_eq!(t.required_capability(), Some(AgentCapability::GithubAccess));
        }
    }

    #[test]
    fn validation() {
        let ls = GithubRepoTool::new(GithubRepoToolKind::Ls, "/tmp");
        assert!(matches!(ls.assess_call(&v(&[])), Some(CallVerdict::Allow)));
        assert!(matches!(
            ls.assess_call(&v(&["src", "main"])),
            Some(CallVerdict::Allow)
        ));
        assert!(matches!(
            ls.assess_call(&v(&["../x"])),
            Some(CallVerdict::Deny { .. })
        ));
        let get = GithubRepoTool::new(GithubRepoToolKind::Get, "/tmp");
        assert!(matches!(
            get.assess_call(&v(&[".github/workflows/ci.yml"])),
            Some(CallVerdict::Allow)
        ));
        assert!(matches!(
            get.assess_call(&v(&[])),
            Some(CallVerdict::Deny { .. })
        ));
        assert!(matches!(
            get.assess_call(&v(&["a.txt", "main", "/etc/x"])),
            Some(CallVerdict::Deny { .. })
        ));
        assert!(matches!(
            get.assess_call(&v(&["a.txt", "main", "../x"])),
            Some(CallVerdict::Deny { .. })
        ));
    }
}
