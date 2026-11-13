// ============================================================
// src/agents/tools/github_push_tool.rs
//
// gh_file_push — çalışma alanındaki bir dosyayı ayarlı GitHub reposuna
// commit'ler ("log → düzelt → commit" döngüsünün yazma adımı).
//
// GÜVENLİK (katmanlı; model'e güvenilmez — bkz. crate::github::guard):
//   1. capability GithubAccess + risk YÜKSEK; assess_call HER ZAMAN Ask
//      (yüksek-risk politikasından bağımsız) ya da Deny döner.
//   2. repo ayardan gelir; dal ayarlardaki izinli dallardan biri olmalı,
//      korumalı dallar (main/master/release/…) ve reponun varsayılan dalı
//      (API'den) YASAK.
//   3. yerel yol çalışma alanı kökü altında (symlink dahil); repo yolunda
//      `.github/`, `.git`, `..` yasak; hassas dosya adları (.env, anahtar,
//      keystore, credentials…) yasak.
//   4. içerik taranır: ikili dosya ve bilinen sır biçimleri reddedilir.
//   5. onay metni içeriği özetler (boyut, sha256, önizleme, CI uyarısı);
//      onaydan sonra içerik yeniden hash'lenir — değiştiyse işlem iptal.
//   6. saatlik hız sınırı; en çok 512 KB; token çıktıya asla girmez.
// ============================================================

use std::collections::HashMap;
use std::path::{Component, Path, PathBuf};
use std::sync::Mutex;

use async_trait::async_trait;

use crate::github::{self, guard, util};
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;

const MAX_BYTES: u64 = 512 * 1024;

/// Onay istenirken hesaplanan içerik özeti (argüman anahtarı → sha256).
/// Çağrı onaylandıktan sonra içerik değiştiyse işlem reddedilir.
pub(super) static APPROVED: Mutex<Option<HashMap<String, String>>> = Mutex::new(None);

pub(super) fn approval_key(arguments: &[String]) -> String {
    arguments
        .iter()
        .map(|a| a.trim())
        .collect::<Vec<_>>()
        .join("\u{1f}")
}

pub struct GithubPushTool {
    workspace_dir: PathBuf,
}

impl GithubPushTool {
    pub fn new(workspace_dir: impl Into<PathBuf>) -> Self {
        Self {
            workspace_dir: workspace_dir.into(),
        }
    }

    /// Yerel dosyayı güvenle okur (kök altında, dosya, boyut sınırı).
    pub(super) fn read_local(&self, local: &str) -> Result<Vec<u8>, String> {
        let root = std::fs::canonicalize(&self.workspace_dir)
            .map_err(|e| format!("çalışma alanı bulunamadı: {e}"))?;
        let file = std::fs::canonicalize(root.join(local))
            .map_err(|e| format!("yerel dosya okunamadı: {e}"))?;
        if !file.starts_with(&root) {
            return Err("yerel yol çalışma alanı dışına çıkıyor".into());
        }
        let meta = std::fs::metadata(&file).map_err(|e| format!("dosya okunamadı: {e}"))?;
        if !meta.is_file() {
            return Err("yerel yol bir dosya değil".into());
        }
        if meta.len() > MAX_BYTES {
            return Err(format!(
                "dosya çok büyük ({} bayt, en çok {MAX_BYTES})",
                meta.len()
            ));
        }
        std::fs::read(&file).map_err(|e| format!("dosya okunamadı: {e}"))
    }
}

pub(super) fn arg(arguments: &[String], i: usize) -> &str {
    arguments.get(i).map(|s| s.trim()).unwrap_or("")
}

pub(super) fn is_safe_relative(path: &str) -> bool {
    let p = Path::new(path);
    !path.is_empty()
        && !p.is_absolute()
        && p.components()
            .all(|c| matches!(c, Component::Normal(_) | Component::CurDir))
}

/// Girdi doğrulaması (yapılandırma/dosya gerektirmeyen kısım).
fn validate(arguments: &[String]) -> Result<(), String> {
    let (local, repo_path, branch, msg) = (
        arg(arguments, 0),
        arg(arguments, 1),
        arg(arguments, 2),
        arg(arguments, 3),
    );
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
    if !util::valid_branch(branch) {
        return Err(format!("geçersiz dal '{branch}'"));
    }
    if guard::is_protected_branch(branch) {
        return Err(format!(
            "'{branch}' korumalı dal; doğrudan commit yasak (örn. fix-ci gibi ayrı bir dal kullan)"
        ));
    }
    if !util::valid_commit_message(msg) {
        return Err("commit mesajı 1-300 karakter olmalı".into());
    }
    if let Some(kind) = guard::find_secret(msg, "") {
        return Err(format!(
            "commit mesajı sır içeriyor gibi görünüyor ({kind})"
        ));
    }
    Ok(())
}

#[async_trait]
impl AgentTool for GithubPushTool {
    fn name(&self) -> &'static str {
        "gh_file_push"
    }

    fn description(&self) -> &'static str {
        "GitHub'a commit için git/terminal YERİNE bunu kullan (cihazda git yoktur). Çalışma alanındaki bir metin dosyasını GitHub reposuna commit'ler. Her çağrı kullanıcı onayı ister. Kurallar: korumalı dallara (main/master/release…) yazılmaz, .github/ ve hassas dosyalar (.env, anahtar, keystore) yasak, içerikte sır/ikili veri olamaz, en çok 512 KB. Argümanlar: [yerel_yol, repo_yolu, dal, commit_mesajı]. Dal, ayarlardaki izinli dallardan biri olmalı."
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
                reason: format!("gh_file_push: {reason}"),
            })
        };
        if let Err(e) = validate(arguments) {
            return deny(e);
        }
        let cfg = match github::config() {
            Ok(c) => c,
            Err(e) => return deny(e),
        };
        let branch = arg(arguments, 2);
        if !cfg.allowed_branches.iter().any(|b| b == branch) {
            return deny(format!(
                "'{branch}' izinli dallar arasında değil ({})",
                cfg.allowed_branches.join(", ")
            ));
        }
        // İçerik onaydan ÖNCE okunur ve taranır: kullanıcı sır içeren bir
        // dosya için hiç onay ekranı görmez; gerisi için tam özet görür.
        if let Some(kind) = guard::find_secret(arg(arguments, 3), cfg.token()) {
            return deny(format!(
                "commit mesajı sır içeriyor gibi görünüyor ({kind})"
            ));
        }
        let bytes = match self.read_local(arg(arguments, 0)) {
            Ok(b) => b,
            Err(e) => return deny(e),
        };
        if let Err(e) = guard::scan_content(&bytes, cfg.token()) {
            return deny(e);
        }
        let mut guard_map = APPROVED.lock().unwrap_or_else(|e| e.into_inner());
        guard_map
            .get_or_insert_with(HashMap::new)
            .insert(approval_key(arguments), guard::sha256_hex(&bytes));
        drop(guard_map);
        Some(CallVerdict::Ask {
            reason: guard::describe_push(
                &cfg.repo,
                arg(arguments, 0),
                arg(arguments, 1),
                branch,
                arg(arguments, 3),
                &bytes,
            ),
        })
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        validate(&arguments).map_err(|e| format!("gh_file_push: {e}"))?;
        let cfg = github::config()?;
        let branch = arg(&arguments, 2).to_string();
        // Onaydan sonra da dal izni yeniden doğrulanır (ayar değişmiş olabilir).
        if !cfg.allowed_branches.iter().any(|b| b == &branch) {
            return Err(format!("'{branch}' izinli dallar arasında değil"));
        }
        if let Some(kind) = guard::find_secret(arg(&arguments, 3), cfg.token()) {
            return Err(format!(
                "gh_file_push: commit mesajı sır içeriyor gibi görünüyor ({kind})"
            ));
        }
        let bytes = self.read_local(arg(&arguments, 0))?;
        guard::scan_content(&bytes, cfg.token()).map_err(|e| format!("gh_file_push: {e}"))?;
        // Onaylanan içerikle aynı mı? Onay kaydı yoksa (ör. uygulama yeniden
        // başladı) güvenli tarafta kalıp reddederiz.
        let approved = {
            let mut m = APPROVED.lock().unwrap_or_else(|e| e.into_inner());
            m.get_or_insert_with(HashMap::new)
                .remove(&approval_key(&arguments))
        };
        match approved {
            Some(h) if h == guard::sha256_hex(&bytes) => {}
            Some(_) => {
                return Err("gh_file_push: dosya onaydan sonra değişti; işlem iptal edildi".into());
            }
            None => {
                return Err(
                    "gh_file_push: bu içerik için onay kaydı yok; isteği yeniden gönder".into(),
                );
            }
        }
        guard::PUSH_LIMIT
            .check()
            .map_err(|e| format!("gh_file_push: {e}"))?;
        github::client::put_file(
            &cfg,
            arg(&arguments, 1),
            &branch,
            arg(&arguments, 3),
            &bytes,
        )
        .await
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn v(items: &[&str]) -> Vec<String> {
        items.iter().map(|s| s.to_string()).collect()
    }

    fn tmp_ws(tag: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!("aether_push_{tag}_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&d);
        std::fs::create_dir_all(&d).unwrap();
        d
    }

    #[test]
    fn metadata_and_risk() {
        let t = GithubPushTool::new("/tmp");
        assert_eq!(t.name(), "gh_file_push");
        assert_eq!(t.risk_level(), RiskLevel::High);
        assert_eq!(t.required_capability(), Some(AgentCapability::GithubAccess));
    }

    #[test]
    fn rejects_bad_input_before_config() {
        let _g = github::TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());
        github::clear_config();
        let t = GithubPushTool::new("/tmp");
        for bad in [
            v(&["/etc/passwd", "a.txt", "fix", "m"]),
            v(&["../x", "a.txt", "fix", "m"]),
            v(&["a.txt", ".github/workflows/ci.yml", "fix", "m"]),
            v(&["a.txt", "../a.txt", "fix", "m"]),
            v(&["a.txt", "a.txt", "-x", "m"]),
            v(&["a.txt", "a.txt", "fix", "  "]),
            v(&["a.txt", "a.txt", "main", "m"]),
            v(&["a.txt", "a.txt", "release/1", "m"]),
            v(&[".env", ".env", "fix", "m"]),
            v(&["k.txt", "android/key.properties", "fix", "m"]),
            v(&[
                "a.txt",
                "a.txt",
                "fix",
                "token ghp_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
            ]),
            v(&["a.txt"]),
        ] {
            assert!(
                matches!(t.assess_call(&bad), Some(CallVerdict::Deny { .. })),
                "{bad:?}"
            );
        }
    }

    #[test]
    fn needs_config_allowed_branch_content_scan_and_approval_binding() {
        let _g = github::TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());
        github::clear_config();
        let ws = tmp_ws("flow");
        std::fs::write(ws.join("a.rs"), "fn main() {}\n").unwrap();
        std::fs::write(ws.join("bad.rs"), format!("k=\"ghp_{}\"", "z".repeat(36))).unwrap();
        std::fs::write(ws.join("bin.dat"), [1u8, 0, 2]).unwrap();
        let t = GithubPushTool::new(&ws);
        let ok = v(&["a.rs", "src/a.rs", "fix-ci", "fix: ci"]);
        // Yapılandırma yok → ret.
        assert!(matches!(t.assess_call(&ok), Some(CallVerdict::Deny { .. })));
        github::set_config("a/b", "ghp_0123456789abcdefghij", &["fix-ci".into()]).unwrap();
        // İzinli dal + temiz içerik → onay (özet içerir).
        match t.assess_call(&ok) {
            Some(CallVerdict::Ask { reason }) => {
                assert!(
                    reason.contains("sha256=") && reason.contains("| fn main"),
                    "{reason}"
                );
            }
            other => panic!("Ask bekleniyordu: {other:?}"),
        }
        // Sır içeren / ikili dosya → onay ekranı bile yok.
        for bad in [
            v(&["bad.rs", "src/bad.rs", "fix-ci", "m"]),
            v(&["bin.dat", "src/bin.dat", "fix-ci", "m"]),
            v(&["a.rs", "src/a.rs", "baska", "m"]),
            v(&["yok.rs", "src/yok.rs", "fix-ci", "m"]),
        ] {
            assert!(
                matches!(t.assess_call(&bad), Some(CallVerdict::Deny { .. })),
                "{bad:?}"
            );
        }
        // Onay kaydı içerikle bağlı: onaydan sonra dosya değişirse hash tutmaz.
        let key = approval_key(&ok);
        let rec = APPROVED
            .lock()
            .unwrap()
            .as_ref()
            .unwrap()
            .get(&key)
            .cloned()
            .unwrap();
        assert_eq!(rec, guard::sha256_hex(b"fn main() {}\n"));
        assert_ne!(rec, guard::sha256_hex(b"fn evil() {}\n"));
        github::clear_config();
        let _ = std::fs::remove_dir_all(&ws);
    }
}
