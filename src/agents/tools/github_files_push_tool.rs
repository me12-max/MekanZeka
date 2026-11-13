// ============================================================
// src/agents/tools/github_files_push_tool.rs
//
// gh_files_push — çalışma alanındaki BİRDEN ÇOK dosyayı ayarlı GitHub reposuna
// TEK commit olarak yazar (Git Data API; bkz. github::extras::commit_files).
//
// `gh_file_push` ile AYNI güvenlik modeli, küme düzeyinde:
//   1. capability GithubAccess + risk YÜKSEK; assess_call her zaman Ask ya da Deny.
//   2. dal ayardaki izinli dallardan biri, korumalı değil; mesaj sır içermez
//      (bağlı token tam eşleşmesi dâhil).
//   3. her yerel yol çalışma alanı altında, her repo yolu geçerli ve hassas değil;
//      yinelenen repo yolu yok; en çok MAX_COMMIT_FILES dosya, toplam MAX_COMMIT_BYTES.
//   4. HER dosyanın içeriği taranır (ikili/sır → onay ekranı bile yok).
//   5. onay metni her dosyayı (boyut, sha256) ve küme özetini gösterir; onaydan
//      sonra tüm küme yeniden okunup özeti hesaplanır — bir bayt bile değiştiyse iptal.
//   6. onay tek kullanımlık; saatlik hız sınırı (tek commit = 1 işlem).
//
// Argümanlar: [mesaj, dal, yerel1, repo1, yerel2, repo2, ...]
// ============================================================

use std::path::PathBuf;

use async_trait::async_trait;

use super::github_push_tool::{APPROVED, GithubPushTool, approval_key, arg, is_safe_relative};
use crate::github::extras::{MAX_COMMIT_BYTES, MAX_COMMIT_FILES};
use crate::github::{self, guard, util};
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;

pub struct GithubFilesPushTool {
    reader: GithubPushTool,
}

impl GithubFilesPushTool {
    pub fn new(workspace_dir: impl Into<PathBuf>) -> Self {
        Self {
            reader: GithubPushTool::new(workspace_dir),
        }
    }

    /// Tüm dosyaları güvenle okur ve tarar. Döner: (yerel, repo_yolu, bayt) listesi.
    fn load(
        &self,
        arguments: &[String],
        token: &str,
    ) -> Result<Vec<(String, String, Vec<u8>)>, String> {
        let pairs = parse_pairs(arguments)?;
        let mut out = Vec::with_capacity(pairs.len());
        let mut total = 0usize;
        for (local, repo_path) in pairs {
            let bytes = self.reader.read_local(local)?;
            guard::scan_content(&bytes, token).map_err(|e| format!("{local}: {e}"))?;
            total += bytes.len();
            if total > MAX_COMMIT_BYTES {
                return Err(format!(
                    "toplam boyut çok büyük (en çok {MAX_COMMIT_BYTES} bayt)"
                ));
            }
            out.push((local.to_string(), repo_path.to_string(), bytes));
        }
        Ok(out)
    }
}

/// [mesaj, dal, yerel1, repo1, ...] içinden (yerel, repo) çiftleri; girdi doğrulaması.
fn parse_pairs(arguments: &[String]) -> Result<Vec<(&str, &str)>, String> {
    let (msg, branch) = (arg(arguments, 0), arg(arguments, 1));
    if !util::valid_commit_message(msg) {
        return Err("commit mesajı 1-300 karakter olmalı".into());
    }
    if !util::valid_branch(branch) {
        return Err(format!("geçersiz dal '{branch}'"));
    }
    if guard::is_protected_branch(branch) {
        return Err(format!(
            "'{branch}' korumalı dal; doğrudan commit yasak (örn. fix-ci gibi ayrı bir dal kullan)"
        ));
    }
    let rest = arguments.get(2..).unwrap_or(&[]);
    if rest.is_empty() || rest.len() % 2 != 0 {
        return Err("dosyalar [yerel_yol, repo_yolu] çiftleri olmalı (en az bir çift)".into());
    }
    if rest.len() / 2 > MAX_COMMIT_FILES {
        return Err(format!("tek commit'te en çok {MAX_COMMIT_FILES} dosya"));
    }
    let mut seen = std::collections::HashSet::new();
    let mut pairs = Vec::new();
    for c in rest.chunks(2) {
        let (local, repo_path) = (c[0].trim(), c[1].trim());
        if !is_safe_relative(local) {
            return Err(format!(
                "yerel yol çalışma alanı içinde göreli olmalı: '{local}'"
            ));
        }
        if !util::valid_repo_path(repo_path) {
            return Err(format!(
                "geçersiz repo yolu '{repo_path}' (.github/.git/.. yasak)"
            ));
        }
        if guard::is_sensitive_path(repo_path) || guard::is_sensitive_path(local) {
            return Err("hassas dosya adı (anahtar/sır/.env benzeri) push edilemez".into());
        }
        if !seen.insert(repo_path) {
            return Err(format!("yinelenen repo yolu '{repo_path}'"));
        }
        pairs.push((local, repo_path));
    }
    Ok(pairs)
}

/// Küme özeti: sıraya, yola ve içeriğe bağlı tek sha256.
fn set_digest(files: &[(String, String, Vec<u8>)]) -> String {
    let mut acc = Vec::new();
    for (local, repo_path, bytes) in files {
        acc.extend_from_slice(local.as_bytes());
        acc.push(0);
        acc.extend_from_slice(repo_path.as_bytes());
        acc.push(0);
        acc.extend_from_slice(guard::sha256_hex(bytes).as_bytes());
        acc.push(0);
    }
    guard::sha256_hex(&acc)
}

fn describe(
    repo: &str,
    branch: &str,
    message: &str,
    files: &[(String, String, Vec<u8>)],
) -> String {
    let total: usize = files.iter().map(|(_, _, b)| b.len()).sum();
    let mut out = format!(
        "GitHub'a TEK commit: {repo} @ {branch} (dal yoksa varsayılan daldan oluşturulur)\n\
         {} dosya, toplam {total} bayt, küme sha256={}…\nmesaj: {}",
        files.len(),
        &set_digest(files)[..12],
        message.trim().lines().next().unwrap_or("")
    );
    let mut ci = false;
    for (local, repo_path, bytes) in files {
        let mark = if guard::is_ci_sensitive(repo_path) {
            ci = true;
            " ⚠"
        } else {
            ""
        };
        out.push_str(&format!(
            "\n  • {local} → {repo_path} ({} bayt, sha256={}…){mark}",
            bytes.len(),
            &guard::sha256_hex(bytes)[..12]
        ));
    }
    if ci {
        out.push_str(
            "\n⚠ İşaretli dosyalar CI/derleme sırasında kod çalıştırabilir; içeriği dikkatle incele.",
        );
    }
    out
}

fn key(arguments: &[String]) -> String {
    format!("files\u{1f}{}", approval_key(arguments))
}

#[async_trait]
impl AgentTool for GithubFilesPushTool {
    fn name(&self) -> &'static str {
        "gh_files_push"
    }

    fn description(&self) -> &'static str {
        "Birden çok dosyayı TEK commit olarak GitHub'a yazar (git/terminal YERİNE; cihazda git yoktur). Her çağrı kullanıcı onayı ister. Kurallar gh_file_push ile aynı: korumalı dallara yazılmaz, .github/ ve hassas dosyalar yasak, içerikte sır/ikili veri olamaz; en çok 20 dosya, toplam 1 MB. Argümanlar: [commit_mesajı, dal, yerel_yol1, repo_yolu1, yerel_yol2, repo_yolu2, ...]. Dal, ayarlardaki izinli dallardan biri olmalı."
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(AgentCapability::GithubAccess)
    }

    fn risk_level(&self) -> RiskLevel {
        RiskLevel::High
    }

    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        let deny = |reason: String| {
            Some(CallVerdict::Deny {
                reason: format!("gh_files_push: {reason}"),
            })
        };
        if let Err(e) = parse_pairs(arguments) {
            return deny(e);
        }
        let cfg = match github::config() {
            Ok(c) => c,
            Err(e) => return deny(e),
        };
        let branch = arg(arguments, 1);
        if !cfg.allowed_branches.iter().any(|b| b == branch) {
            return deny(format!(
                "'{branch}' izinli dallar arasında değil ({})",
                cfg.allowed_branches.join(", ")
            ));
        }
        if let Some(kind) = guard::find_secret(arg(arguments, 0), cfg.token()) {
            return deny(format!(
                "commit mesajı sır içeriyor gibi görünüyor ({kind})"
            ));
        }
        let files = match self.load(arguments, cfg.token()) {
            Ok(f) => f,
            Err(e) => return deny(e),
        };
        APPROVED
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get_or_insert_with(Default::default)
            .insert(key(arguments), set_digest(&files));
        Some(CallVerdict::Ask {
            reason: describe(&cfg.repo, branch, arg(arguments, 0), &files),
        })
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        let fail = |e: String| format!("gh_files_push: {e}");
        parse_pairs(&arguments).map_err(fail)?;
        let cfg = github::config()?;
        let branch = arg(&arguments, 1).to_string();
        if !cfg.allowed_branches.iter().any(|b| b == &branch) {
            return Err(fail(format!("'{branch}' izinli dallar arasında değil")));
        }
        if let Some(kind) = guard::find_secret(arg(&arguments, 0), cfg.token()) {
            return Err(fail(format!(
                "commit mesajı sır içeriyor gibi görünüyor ({kind})"
            )));
        }
        let files = self.load(&arguments, cfg.token()).map_err(fail)?;
        let approved = APPROVED
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get_or_insert_with(Default::default)
            .remove(&key(&arguments));
        match approved {
            Some(h) if h == set_digest(&files) => {}
            Some(_) => {
                return Err(fail(
                    "dosyalar onaydan sonra değişti; işlem iptal edildi".into(),
                ));
            }
            None => {
                return Err(fail(
                    "bu içerik için onay kaydı yok; isteği yeniden gönder".into(),
                ));
            }
        }
        guard::PUSH_LIMIT.check().map_err(fail)?;
        let payload: Vec<(String, Vec<u8>)> =
            files.into_iter().map(|(_, repo, b)| (repo, b)).collect();
        github::extras::commit_files(&cfg, &branch, arg(&arguments, 0), &payload).await
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn v(items: &[&str]) -> Vec<String> {
        items.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn metadata_and_risk() {
        let t = GithubFilesPushTool::new("/tmp");
        assert_eq!(t.name(), "gh_files_push");
        assert_eq!(t.risk_level(), RiskLevel::High);
        assert_eq!(t.required_capability(), Some(AgentCapability::GithubAccess));
    }

    #[test]
    fn rejects_bad_input_before_config_or_disk() {
        let t = GithubFilesPushTool::new("/tmp");
        let many: Vec<String> = ["m", "fix"]
            .iter()
            .map(|s| s.to_string())
            .chain((0..21).flat_map(|i| [format!("l{i}.rs"), format!("src/f{i}.rs")]))
            .collect();
        for bad in [
            v(&[]),
            v(&["m", "fix"]),                                         // dosya yok
            v(&["m", "fix", "a.rs"]),                                 // tek kalan
            v(&["m", "main", "a.rs", "src/a.rs"]),                    // korumalı dal
            v(&["m", "-x", "a.rs", "src/a.rs"]),                      // geçersiz dal
            v(&["  ", "fix", "a.rs", "src/a.rs"]),                    // boş mesaj
            v(&["m", "fix", "/etc/passwd", "src/a.rs"]),              // mutlak yol
            v(&["m", "fix", "../x", "src/a.rs"]),                     // kaçış
            v(&["m", "fix", "a.rs", ".github/workflows/c.yml"]),      // CI yolu
            v(&["m", "fix", "a.rs", "src/.env"]),                     // hassas
            v(&["m", "fix", "a.rs", "src/a.rs", "b.rs", "src/a.rs"]), // yinelenen
        ] {
            assert!(
                matches!(t.assess_call(&bad), Some(CallVerdict::Deny { .. })),
                "{bad:?}"
            );
        }
        assert!(matches!(
            t.assess_call(&many),
            Some(CallVerdict::Deny { .. })
        ));
    }

    #[test]
    fn set_digest_binds_paths_order_and_content() {
        let a = vec![("a".into(), "x".into(), b"1".to_vec())];
        let b = vec![("a".into(), "y".into(), b"1".to_vec())];
        let c = vec![("a".into(), "x".into(), b"2".to_vec())];
        assert_ne!(set_digest(&a), set_digest(&b));
        assert_ne!(set_digest(&a), set_digest(&c));
        let two = vec![a[0].clone(), b[0].clone()];
        let rev = vec![b[0].clone(), a[0].clone()];
        assert_ne!(set_digest(&two), set_digest(&rev));
    }
}
