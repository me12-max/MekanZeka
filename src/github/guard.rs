// ============================================================
// src/github/guard.rs
//
// GitHub YAZMA güvenlik katmanı (gh_file_push, gh_workflow_dispatch).
// Model'e güvenmeden, deterministik kurallarla:
//
//   • korumalı dallar (main/master/release/… ) — push'a kapalı
//   • hassas dosya adları (.env, anahtar/keystore, credentials…)
//   • içerik taraması: ikili dosya ve bilinen sır biçimleri (token,
//     özel anahtar, bulut anahtarı) → push reddedilir
//   • CI'da çalışabilen dosyalar için onay metninde uyarı
//   • saatlik hız sınırı (push / dispatch)
//   • onay metni için içerik özeti (boyut, sha256, önizleme)
//
// Hepsi saf fonksiyondur; ağ ya da dosya erişimi yoktur (test edilebilir).
// ============================================================

use std::collections::VecDeque;
use std::sync::Mutex;
use std::time::{Duration, Instant};

use sha2::{Digest, Sha256};

/// Saatlik üst sınırlar (tek oturumda kontrolden çıkan döngüye karşı).
pub const MAX_PUSHES_PER_HOUR: usize = 10;
pub const MAX_DISPATCHES_PER_HOUR: usize = 20;
pub const MAX_PRS_PER_HOUR: usize = 5;
const WINDOW: Duration = Duration::from_secs(3600);

/// Kayan pencere hız sınırlayıcı.
pub struct RateLimiter {
    hits: Mutex<VecDeque<Instant>>,
    max: usize,
}

impl RateLimiter {
    pub const fn new(max: usize) -> Self {
        Self {
            hits: Mutex::new(VecDeque::new()),
            max,
        }
    }

    pub fn check(&self) -> Result<(), String> {
        self.check_at(Instant::now())
    }

    pub fn check_at(&self, now: Instant) -> Result<(), String> {
        let mut q = self.hits.lock().unwrap_or_else(|e| e.into_inner());
        while let Some(front) = q.front() {
            if now.saturating_duration_since(*front) >= WINDOW {
                q.pop_front();
            } else {
                break;
            }
        }
        if q.len() >= self.max {
            return Err(format!(
                "saatlik sınıra ulaşıldı ({} işlem/saat); daha sonra tekrar dene",
                self.max
            ));
        }
        q.push_back(now);
        Ok(())
    }
}

pub static PUSH_LIMIT: RateLimiter = RateLimiter::new(MAX_PUSHES_PER_HOUR);
pub static DISPATCH_LIMIT: RateLimiter = RateLimiter::new(MAX_DISPATCHES_PER_HOUR);
pub static PR_LIMIT: RateLimiter = RateLimiter::new(MAX_PRS_PER_HOUR);

/// Doğrudan commit'e kapalı dallar (varsayılan dal ayrıca API'den kontrol edilir).
pub fn is_protected_branch(b: &str) -> bool {
    let l = b.to_ascii_lowercase();
    matches!(
        l.as_str(),
        "main"
            | "master"
            | "trunk"
            | "develop"
            | "development"
            | "production"
            | "prod"
            | "stable"
            | "head"
    ) || l.starts_with("release/")
        || l.starts_with("release-")
        || l.starts_with("releases/")
        || l.starts_with("hotfix/")
}

fn basename(path: &str) -> &str {
    path.rsplit('/').next().unwrap_or(path)
}

/// Sır/anahtar içerme olasılığı yüksek dosya adları (push yasak).
pub fn is_sensitive_path(path: &str) -> bool {
    let b = basename(path).to_ascii_lowercase();
    if b == ".env" || b.starts_with(".env.") {
        return true;
    }
    const EXACT: [&str; 12] = [
        "id_rsa",
        "id_dsa",
        "id_ecdsa",
        "id_ed25519",
        "key.properties",
        ".npmrc",
        ".netrc",
        ".pypirc",
        ".htpasswd",
        "service-account.json",
        "keystore.properties",
        "known_hosts",
    ];
    if EXACT.contains(&b.as_str()) {
        return true;
    }
    const EXT: [&str; 9] = [
        "pem", "key", "p12", "pfx", "jks", "keystore", "kdbx", "p8", "ppk",
    ];
    let ext = b.rsplit_once('.').map(|(_, e)| e).unwrap_or("");
    if EXT.contains(&ext) {
        return true;
    }
    const WORDS: [&str; 6] = [
        "secret",
        "credential",
        "password",
        "passwd",
        "private_key",
        "privatekey",
    ];
    const CFG: [&str; 10] = [
        "json",
        "yml",
        "yaml",
        "env",
        "txt",
        "properties",
        "ini",
        "conf",
        "cfg",
        "toml",
    ];
    WORDS.iter().any(|w| b.contains(w)) && CFG.contains(&ext)
}

/// CI/derleme sırasında kod çalıştırabilen dosya mı? (onay metninde uyarı)
pub fn is_ci_sensitive(path: &str) -> bool {
    let l = path.to_ascii_lowercase();
    let b = basename(&l);
    const NAMES: [&str; 16] = [
        "package.json",
        "makefile",
        "dockerfile",
        "build.gradle",
        "build.gradle.kts",
        "settings.gradle",
        "gradlew",
        "pubspec.yaml",
        "cargo.toml",
        "build.rs",
        "pom.xml",
        "setup.py",
        "pyproject.toml",
        "requirements.txt",
        ".gitmodules",
        "justfile",
    ];
    let ext = b.rsplit_once('.').map(|(_, e)| e).unwrap_or("");
    NAMES.contains(&b)
        || matches!(ext, "sh" | "bat" | "ps1" | "gradle")
        || l.starts_with("scripts/")
        || l.starts_with("tool/")
        || l.starts_with("ci/")
}

/// `prefix`ten sonra en az `min` adet `ok` karakteri gelen bir geçiş var mı?
fn has_token(text: &str, prefix: &str, min: usize, ok: impl Fn(char) -> bool) -> bool {
    let mut from = 0;
    while let Some(i) = text[from..].find(prefix) {
        let start = from + i + prefix.len();
        let n = text[start..].chars().take_while(|c| ok(*c)).count();
        if n >= min {
            return true;
        }
        from = start;
    }
    false
}

fn word(c: char) -> bool {
    c.is_ascii_alphanumeric() || c == '_' || c == '-'
}

/// Bilinen sır biçimlerini arar; bulursa türünü döndürür (değeri ASLA döndürmez).
pub fn find_secret(text: &str, exact_token: &str) -> Option<&'static str> {
    if exact_token.len() >= 20 && text.contains(exact_token) {
        return Some("bağlı GitHub token'ı");
    }
    for p in ["ghp_", "gho_", "ghu_", "ghs_", "ghr_"] {
        if has_token(text, p, 30, word) {
            return Some("GitHub token'ı");
        }
    }
    if has_token(text, "github_pat_", 30, word) {
        return Some("GitHub fine-grained token'ı");
    }
    if has_token(text, "AKIA", 16, |c| {
        c.is_ascii_uppercase() || c.is_ascii_digit()
    }) {
        return Some("AWS erişim anahtarı");
    }
    if has_token(text, "AIza", 35, word) {
        return Some("Google API anahtarı");
    }
    if has_token(text, "sk-ant-", 20, word) {
        return Some("Anthropic API anahtarı");
    }
    if has_token(text, "sk-", 32, |c| c.is_ascii_alphanumeric()) {
        return Some("OpenAI tarzı API anahtarı");
    }
    if has_token(text, "xoxb-", 10, word)
        || has_token(text, "xoxp-", 10, word)
        || has_token(text, "xoxa-", 10, word)
    {
        return Some("Slack token'ı");
    }
    if has_token(text, "glpat-", 20, word) {
        return Some("GitLab token'ı");
    }
    if text.contains("PRIVATE KEY-----") && text.contains("-----BEGIN") {
        return Some("özel anahtar (PRIVATE KEY)");
    }
    None
}

/// Push edilecek içerik için son kontrol: ikili değil, sır içermiyor.
pub fn scan_content(bytes: &[u8], exact_token: &str) -> Result<(), String> {
    let head = &bytes[..bytes.len().min(8192)];
    if head.contains(&0) {
        return Err("ikili dosya push edilemez (yalnızca metin/kaynak kod)".into());
    }
    let text = String::from_utf8_lossy(bytes);
    if let Some(kind) = find_secret(&text, exact_token) {
        return Err(format!(
            "içerik bir sır içeriyor gibi görünüyor ({kind}); push reddedildi"
        ));
    }
    Ok(())
}

pub fn sha256_hex(bytes: &[u8]) -> String {
    let h: [u8; 32] = Sha256::digest(bytes).into();
    hex::encode(h)
}

/// Onay ekranında gösterilecek özet (kullanıcı TAM OLARAK ne gideceğini görür).
pub fn describe_push(
    repo: &str,
    local: &str,
    repo_path: &str,
    branch: &str,
    message: &str,
    bytes: &[u8],
) -> String {
    let text = String::from_utf8_lossy(bytes);
    let lines = text.lines().count();
    let preview: Vec<String> = text
        .lines()
        .filter(|l| !l.trim().is_empty())
        .take(3)
        .map(|l| {
            let clean: String = l.chars().filter(|c| !c.is_control()).take(80).collect();
            format!("  | {clean}")
        })
        .collect();
    let mut out = format!(
        "GitHub'a commit: {repo} ← {local} → {repo_path} @ {branch} (dal yoksa varsayılan daldan oluşturulur)\n\
         {} bayt, {lines} satır, sha256={}…\nmesaj: {}",
        bytes.len(),
        &sha256_hex(bytes)[..12],
        message.trim().lines().next().unwrap_or("")
    );
    if is_ci_sensitive(repo_path) {
        out.push_str(
            "\n⚠ Bu dosya CI/derleme sırasında kod çalıştırabilir; içeriği dikkatle incele.",
        );
    }
    if !preview.is_empty() {
        out.push_str("\nönizleme:\n");
        out.push_str(&preview.join("\n"));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn protected_branches() {
        for b in [
            "main",
            "Master",
            "release/1.0",
            "release-2",
            "hotfix/x",
            "production",
            "HEAD",
        ] {
            assert!(is_protected_branch(b), "{b}");
        }
        for b in ["fix-ci", "feature/x", "dev", "agent/fix-1"] {
            assert!(!is_protected_branch(b), "{b}");
        }
    }

    #[test]
    fn sensitive_paths() {
        for p in [
            ".env",
            "app/.env.local",
            "android/key.properties",
            "a/release.jks",
            "x/id_rsa",
            "cert.pem",
            "config/secrets.json",
            "db_password.txt",
            "svc/service-account.json",
        ] {
            assert!(is_sensitive_path(p), "{p}");
        }
        for p in [
            "src/main.rs",
            "README.md",
            "src/secret_scanner.rs",
            "docs/password.md",
            "lib/a.dart",
        ] {
            assert!(!is_sensitive_path(p), "{p}");
        }
    }

    #[test]
    fn ci_sensitive_paths() {
        assert!(is_ci_sensitive("package.json"));
        assert!(is_ci_sensitive("a/build.gradle"));
        assert!(is_ci_sensitive("scripts/x.py"));
        assert!(is_ci_sensitive("run.sh"));
        assert!(!is_ci_sensitive("src/lib.rs"));
    }

    #[test]
    fn detects_secrets_without_false_positives() {
        let gh = format!("token = \"ghp_{}\"", "a1B2c3D4e5".repeat(4));
        assert_eq!(find_secret(&gh, ""), Some("GitHub token'ı"));
        assert!(find_secret("let x = \"ghp_short\";", "").is_none());
        let pat = format!("github_pat_{}", "A1b2C3d4E5".repeat(4));
        assert!(find_secret(&pat, "").is_some());
        assert!(find_secret("AKIAABCDEFGHIJKLMNOP", "").is_some());
        assert!(find_secret("AKIA short", "").is_none());
        assert!(find_secret("-----BEGIN RSA PRIVATE KEY-----\nabc", "").is_some());
        assert!(find_secret("sk-ant-api03-abcdefghijklmnopqrstuvwxyz", "").is_some());
        assert!(find_secret("task-list and risk-free", "").is_none());
        assert!(find_secret("normal kaynak kod fn main() {}", "").is_none());
        // Bağlı token'ın kendisi her biçimde yakalanır.
        assert!(
            find_secret(
                "x tok_exact_value_1234567890 y",
                "tok_exact_value_1234567890"
            )
            .is_some()
        );
    }

    #[test]
    fn scan_rejects_binary_and_secrets() {
        assert!(scan_content(b"fn main() {}\n", "").is_ok());
        assert!(scan_content(&[0x50, 0x4b, 0, 3], "").is_err());
        let bad = format!("k=ghp_{}", "x".repeat(36));
        let e = scan_content(bad.as_bytes(), "").unwrap_err();
        assert!(!e.contains("ghp_x"), "değer sızmamalı: {e}");
    }

    #[test]
    fn rate_limiter_window() {
        let rl = RateLimiter::new(2);
        let t0 = Instant::now();
        assert!(rl.check_at(t0).is_ok());
        assert!(rl.check_at(t0).is_ok());
        assert!(rl.check_at(t0).is_err());
        assert!(rl.check_at(t0 + WINDOW + Duration::from_secs(1)).is_ok());
    }

    #[test]
    fn describe_shows_what_goes_out() {
        let d = describe_push(
            "a/b",
            "x.rs",
            "src/x.rs",
            "fix-ci",
            "fix: a",
            b"line1\n\nline2\n",
        );
        assert!(d.contains("a/b") && d.contains("fix-ci") && d.contains("sha256="));
        assert!(d.contains("| line1") && d.contains("| line2"));
        let d2 = describe_push("a/b", "p", "package.json", "fix", "m", b"{}");
        assert!(d2.contains("⚠"));
        assert_eq!(sha256_hex(b"abc").len(), 64);
        assert!(sha256_hex(b"abc").starts_with("ba7816bf"));
    }
}
