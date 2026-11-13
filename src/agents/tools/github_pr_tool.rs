// ============================================================
// src/agents/tools/github_pr_tool.rs
//
// gh_pr_create — izinli bir daldan reponun varsayılan dalına Pull Request açar
// ("log → düzelt → commit → PR" döngüsünün son adımı).
//
// GÜVENLİK: capability GithubAccess, risk YÜKSEK, assess_call her zaman Ask
// (ya da Deny). Kaynak dal ayarlardaki izinli dallardan biri ve korumalı
// olmayan bir dal olmalı; hedef HER ZAMAN varsayılan daldır (agent seçemez).
// Birleştirme (merge) aracı YOKTUR — onu insan yapar. Başlık/açıklama sır
// taramasından geçer; saatlik hız sınırı vardır.
// ============================================================

use async_trait::async_trait;

use crate::github::{self, guard, util};
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;

pub struct GithubPrTool;

fn arg(arguments: &[String], i: usize) -> &str {
    arguments.get(i).map(|s| s.trim()).unwrap_or("")
}

fn validate(arguments: &[String]) -> Result<(), String> {
    let (title, head, body) = (arg(arguments, 0), arg(arguments, 1), arg(arguments, 2));
    if title.is_empty() || title.chars().count() > 150 || title.chars().any(|c| c.is_control()) {
        return Err("başlık 1-150 karakter, tek satır olmalı".into());
    }
    if !util::valid_branch(head) {
        return Err(format!("geçersiz dal '{head}'"));
    }
    if guard::is_protected_branch(head) {
        return Err(format!("'{head}' korumalı dal; PR kaynağı olamaz"));
    }
    if body.chars().count() > 2000 {
        return Err("açıklama en çok 2000 karakter olabilir".into());
    }
    for text in [title, body] {
        if let Some(kind) = guard::find_secret(text, "") {
            return Err(format!("metin sır içeriyor gibi görünüyor ({kind})"));
        }
    }
    Ok(())
}

/// Başlık + açıklama, BAĞLI token'ın tam eşleşmesiyle de taranır (desen taraması
/// kısa/özel biçimli token'ı kaçırabilir).
fn scan_texts(arguments: &[String], token: &str) -> Result<(), String> {
    for text in [arg(arguments, 0), arg(arguments, 2)] {
        if let Some(kind) = guard::find_secret(text, token) {
            return Err(format!("metin sır içeriyor gibi görünüyor ({kind})"));
        }
    }
    Ok(())
}

#[async_trait]
impl AgentTool for GithubPrTool {
    fn name(&self) -> &'static str {
        "gh_pr_create"
    }

    fn description(&self) -> &'static str {
        "GitHub'da Pull Request açar (onay gerekir). Hedef her zaman reponun varsayılan dalıdır; birleştirme yapılmaz. Argümanlar: [başlık, kaynak_dal, (ops.) açıklama]. Kaynak dal, ayarlardaki izinli dallardan biri olmalı (korumalı dallar olamaz)."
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
                reason: format!("gh_pr_create: {reason}"),
            })
        };
        if let Err(e) = validate(arguments) {
            return deny(e);
        }
        let cfg = match github::config() {
            Ok(c) => c,
            Err(e) => return deny(e),
        };
        let head = arg(arguments, 1);
        if !cfg.allowed_branches.iter().any(|b| b == head) {
            return deny(format!(
                "'{head}' izinli dallar arasında değil ({})",
                cfg.allowed_branches.join(", ")
            ));
        }
        if let Err(e) = scan_texts(arguments, cfg.token()) {
            return deny(e);
        }
        Some(CallVerdict::Ask {
            reason: format!(
                "GitHub'da PR aç: {} — {head} → varsayılan dal\nbaşlık: {}",
                cfg.repo,
                arg(arguments, 0)
            ),
        })
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        validate(&arguments).map_err(|e| format!("gh_pr_create: {e}"))?;
        let cfg = github::config()?;
        let head = arg(&arguments, 1).to_string();
        if !cfg.allowed_branches.iter().any(|b| b == &head) {
            return Err(format!("'{head}' izinli dallar arasında değil"));
        }
        scan_texts(&arguments, cfg.token()).map_err(|e| format!("gh_pr_create: {e}"))?;
        guard::PR_LIMIT
            .check()
            .map_err(|e| format!("gh_pr_create: {e}"))?;
        github::extras::create_pr(&cfg, &head, arg(&arguments, 0), arg(&arguments, 2)).await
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
        let t = GithubPrTool;
        assert_eq!(t.name(), "gh_pr_create");
        assert_eq!(t.risk_level(), RiskLevel::High);
        assert_eq!(t.required_capability(), Some(AgentCapability::GithubAccess));
    }

    #[test]
    fn validation_and_approval() {
        let _g = github::TEST_LOCK.lock().unwrap_or_else(|e| e.into_inner());
        github::clear_config();
        let t = GithubPrTool;
        for bad in [
            v(&[]),
            v(&["", "fix-ci"]),
            v(&["a\nb", "fix-ci"]),
            v(&["t", "main"]),
            v(&["t", "release/1"]),
            v(&["t", "-x"]),
            v(&["t", "fix-ci", &"x".repeat(2001)]),
            v(&["t ghp_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "fix-ci"]),
        ] {
            assert!(
                matches!(t.assess_call(&bad), Some(CallVerdict::Deny { .. })),
                "{bad:?}"
            );
        }
        let ok = v(&["Fix: math", "fix-ci", "açıklama"]);
        // Yapılandırma yok → ret.
        assert!(matches!(t.assess_call(&ok), Some(CallVerdict::Deny { .. })));
        github::set_config("a/b", "ghp_0123456789abcdefghij", &["fix-ci".into()]).unwrap();
        assert!(matches!(t.assess_call(&ok), Some(CallVerdict::Ask { .. })));
        assert!(matches!(
            t.assess_call(&v(&["t", "baska"])),
            Some(CallVerdict::Deny { .. })
        ));
        github::clear_config();
    }
}
