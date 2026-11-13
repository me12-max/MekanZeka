// ============================================================
// src/github/mod.rs
//
// GitHub bağlantısı: yapılandırma (bellekte) + REST istemcisi.
//
// Token YALNIZCA bellekte tutulur (kalıcı saklama Flutter tarafında
// flutter_secure_storage'dadır; uygulama açılışında set_github_config
// ile yeniden verilir). Token hiçbir zaman log/audit/araç çıktısına
// yazılmaz (bkz. util::mask_secrets).
// ============================================================

pub mod client;
pub mod extras;
pub mod guard;
#[cfg(test)]
pub(crate) mod mock_tests;
pub mod util;

use std::sync::RwLock;

/// Bağlantı ayarları.
#[derive(Clone)]
pub struct GithubConfig {
    /// "owner/name"
    pub repo: String,
    token: String,
    /// workflow_dispatch için izinli dallar (boş olamaz).
    pub allowed_branches: Vec<String>,
}

impl GithubConfig {
    pub fn token(&self) -> &str {
        &self.token
    }
}

// Token'ın Debug ile sızmaması için elle yazıldı.
impl std::fmt::Debug for GithubConfig {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("GithubConfig")
            .field("repo", &self.repo)
            .field("token", &"***")
            .field("allowed_branches", &self.allowed_branches)
            .finish()
    }
}

static CONFIG: RwLock<Option<GithubConfig>> = RwLock::new(None);

/// Testler global CONFIG'i paylaştığı için sıralanır.
#[cfg(test)]
pub(crate) static TEST_LOCK: std::sync::Mutex<()> = std::sync::Mutex::new(());

/// Ayarları doğrulayıp saklar.
pub fn set_config(repo: &str, token: &str, branches: &[String]) -> Result<(), String> {
    let repo = repo.trim();
    if !util::valid_repo(repo) {
        return Err("Repo 'sahip/ad' biçiminde olmalı".into());
    }
    let token = token.trim();
    if token.len() < 20 || token.len() > 255 || token.chars().any(|c| c.is_whitespace()) {
        return Err("Token geçersiz görünüyor".into());
    }
    let mut allowed: Vec<String> = Vec::new();
    for b in branches {
        let b = b.trim();
        if b.is_empty() {
            continue;
        }
        if !util::valid_branch(b) {
            return Err(format!("Geçersiz dal adı: '{b}'"));
        }
        if !allowed.iter().any(|x| x == b) {
            allowed.push(b.to_string());
        }
    }
    if allowed.is_empty() {
        return Err("En az bir izinli dal gerekli (örn. main)".into());
    }
    let cfg = GithubConfig {
        repo: repo.to_string(),
        token: token.to_string(),
        allowed_branches: allowed,
    };
    *CONFIG
        .write()
        .map_err(|_| "Yapılandırma kilidi bozuk".to_string())? = Some(cfg);
    Ok(())
}

pub fn clear_config() {
    if let Ok(mut g) = CONFIG.write() {
        *g = None;
    }
}

pub fn config() -> Result<GithubConfig, String> {
    CONFIG
        .read()
        .map_err(|_| "Yapılandırma kilidi bozuk".to_string())?
        .clone()
        .ok_or_else(|| "GitHub bağlantısı ayarlanmamış (Ayarlar → GitHub)".to_string())
}

/// Ayarlıysa repo adı (token döndürülmez).
pub fn configured_repo() -> Option<String> {
    CONFIG.read().ok()?.as_ref().map(|c| c.repo.clone())
}

#[cfg(test)]
mod tests {
    use super::*;

    // CONFIG global olduğundan tek testte sıralı denenir.
    #[test]
    fn config_lifecycle_and_validation() {
        let _g = TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());
        clear_config();
        assert!(config().is_err());
        assert!(configured_repo().is_none());
        let tok = "ghp_0123456789abcdefghij";
        assert!(set_config("bad", tok, &["main".into()]).is_err());
        assert!(set_config("a/b", "short", &["main".into()]).is_err());
        assert!(set_config("a/b", tok, &[]).is_err());
        assert!(set_config("a/b", tok, &["bad branch".into()]).is_err());
        set_config(
            " a/b ",
            tok,
            &["main".into(), "main".into(), " dev ".into()],
        )
        .unwrap();
        let c = config().unwrap();
        assert_eq!(c.repo, "a/b");
        assert_eq!(c.allowed_branches, vec!["main", "dev"]);
        assert!(!format!("{c:?}").contains("ghp_"));
        assert_eq!(configured_repo().as_deref(), Some("a/b"));
        clear_config();
        assert!(config().is_err());
    }
}
