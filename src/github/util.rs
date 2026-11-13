// ============================================================
// src/github/util.rs
//
// Ağ gerektirmeyen saf yardımcılar: argüman doğrulama, log kırpma,
// token maskeleme. (Birim testleri bağımsız derlenebilir.)
// ============================================================

/// "owner/name" biçimi: her parça [A-Za-z0-9._-], boş değil, ".." yok.
pub fn valid_repo(repo: &str) -> bool {
    let mut parts = repo.split('/');
    let (Some(owner), Some(name), None) = (parts.next(), parts.next(), parts.next()) else {
        return false;
    };
    let ok = |s: &str| {
        !s.is_empty()
            && s.len() <= 100
            && s != "."
            && s != ".."
            && s.chars()
                .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-'))
    };
    ok(owner) && ok(name)
}

/// Workflow: `build.yml` / `ci.yaml` dosya adı ya da sayısal id.
pub fn valid_workflow(w: &str) -> bool {
    if w.is_empty() || w.len() > 100 {
        return false;
    }
    if w.chars().all(|c| c.is_ascii_digit()) {
        return true;
    }
    let lower = w.to_ascii_lowercase();
    (lower.ends_with(".yml") || lower.ends_with(".yaml"))
        && w.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-'))
        && !w.starts_with('.')
}

/// Yazma için repo içi dosya yolu: göreli, `..`/boş parça/`.git` yok,
/// `.github/` yasak (agent CI'ı değiştirip sır sızdıramasın),
/// [A-Za-z0-9._/-], en çok 200.
pub fn valid_repo_path(p: &str) -> bool {
    repo_path_ok(p, false)
}

/// Okuma için: `.github/` okunabilir (CI dosyasını görmek gerekir).
pub fn valid_repo_path_read(p: &str) -> bool {
    repo_path_ok(p, true)
}

fn repo_path_ok(p: &str, allow_dot_github: bool) -> bool {
    if p.is_empty() || p.len() > 200 || p.starts_with('/') || p.ends_with('/') {
        return false;
    }
    if !p
        .chars()
        .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '/' | '-'))
    {
        return false;
    }
    let mut first = true;
    for seg in p.split('/') {
        if seg.is_empty() || seg == "." || seg == ".." {
            return false;
        }
        let low = seg.to_ascii_lowercase();
        if low == ".git" || (first && low == ".github" && !allow_dot_github) {
            return false;
        }
        first = false;
    }
    true
}

/// Commit mesajı: 1..=300 karakter, satır sonu dışında kontrol karakteri yok.
pub fn valid_commit_message(m: &str) -> bool {
    let t = m.trim();
    !t.is_empty() && t.chars().count() <= 300 && !t.chars().any(|c| c.is_control() && c != '\n')
}

/// Standart base64 (dolgulu); GitHub contents API için.
pub fn base64_encode(data: &[u8]) -> String {
    const T: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(data.len().div_ceil(3) * 4);
    for ch in data.chunks(3) {
        let n = (u32::from(ch[0]) << 16)
            | (u32::from(*ch.get(1).unwrap_or(&0)) << 8)
            | u32::from(*ch.get(2).unwrap_or(&0));
        out.push(T[(n >> 18) as usize & 63] as char);
        out.push(T[(n >> 12) as usize & 63] as char);
        out.push(if ch.len() > 1 {
            T[(n >> 6) as usize & 63] as char
        } else {
            '='
        });
        out.push(if ch.len() > 2 {
            T[n as usize & 63] as char
        } else {
            '='
        });
    }
    out
}

/// Dal adı: [A-Za-z0-9._/-], ".." ve baştaki "-"/"/" yok.
pub fn valid_branch(b: &str) -> bool {
    !b.is_empty()
        && b.len() <= 100
        && !b.contains("..")
        && !b.starts_with('-')
        && !b.starts_with('/')
        && !b.ends_with('/')
        && b.chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '/' | '-'))
}

/// Sayısal id (run_id, job_id).
pub fn parse_id(s: &str) -> Result<u64, String> {
    s.trim()
        .parse::<u64>()
        .map_err(|_| format!("Geçersiz sayısal id: '{}'", s.trim()))
}

/// "key=value" girdileri (workflow_dispatch inputs). En çok 10, anahtar
/// [A-Za-z0-9_-], değer ≤ 200 karakter.
pub fn parse_inputs(items: &[String]) -> Result<Vec<(String, String)>, String> {
    if items.len() > 10 {
        return Err("En fazla 10 input verilebilir".into());
    }
    let mut out = Vec::new();
    for it in items {
        let Some((k, v)) = it.split_once('=') else {
            return Err(format!("Input 'anahtar=değer' biçiminde olmalı: '{it}'"));
        };
        let k = k.trim();
        if k.is_empty()
            || k.len() > 50
            || !k
                .chars()
                .all(|c| c.is_ascii_alphanumeric() || matches!(c, '_' | '-'))
        {
            return Err(format!("Geçersiz input anahtarı: '{k}'"));
        }
        if v.chars().count() > 200 {
            return Err(format!("Input değeri çok uzun: '{k}'"));
        }
        out.push((k.to_string(), v.to_string()));
    }
    Ok(out)
}

/// GitHub token önekleriyle başlayan sözcükleri `***` yapar.
pub fn mask_secrets(text: &str) -> String {
    const PREFIXES: [&str; 7] = [
        "github_pat_",
        "ghp_",
        "gho_",
        "ghu_",
        "ghs_",
        "ghr_",
        "Bearer ",
    ];
    let mut out = String::with_capacity(text.len());
    let mut rest = text;
    'outer: while !rest.is_empty() {
        for p in PREFIXES {
            if let Some(tail) = rest.strip_prefix(p) {
                let n = tail
                    .find(|c: char| {
                        !(c.is_ascii_alphanumeric() || c == '_' || c == '-' || c == '.')
                    })
                    .unwrap_or(tail.len());
                if n > 0 {
                    out.push_str("***");
                    rest = &tail[n..];
                    continue 'outer;
                }
            }
        }
        let c = rest.chars().next().unwrap();
        out.push(c);
        rest = &rest[c.len_utf8()..];
    }
    out
}

/// Satır başındaki ISO zaman damgasını ("2026-10-28T08:00:00.123Z ") siler.
fn strip_timestamp(line: &str) -> &str {
    if let Some((first, rest)) = line.split_once(' ')
        && first.len() >= 20
        && first.len() <= 35
        && first.contains('T')
        && first.ends_with('Z')
        && first.chars().next().is_some_and(|c| c.is_ascii_digit())
    {
        return rest;
    }
    line
}

/// Log metninin son `max_lines` satırı; toplam `max_chars` ile sınırlı;
/// zaman damgaları atılır, token'lar maskelenir.
pub fn tail_log(text: &str, max_lines: usize, max_chars: usize) -> String {
    let lines: Vec<&str> = text.lines().map(strip_timestamp).collect();
    let start = lines.len().saturating_sub(max_lines.max(1));
    let mut joined = lines[start..].join("\n");
    if joined.chars().count() > max_chars {
        let skip = joined.chars().count() - max_chars;
        joined = joined.chars().skip(skip).collect();
        joined = format!("…{joined}");
    }
    mask_secrets(&joined)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn repo_validation() {
        assert!(valid_repo("akilos/Yeniaet"));
        assert!(valid_repo("a-b/c_d.e"));
        assert!(!valid_repo("onlyname"));
        assert!(!valid_repo("a/b/c"));
        assert!(!valid_repo("../x"));
        assert!(!valid_repo("a/.."));
        assert!(!valid_repo("a/b c"));
        assert!(!valid_repo("/b"));
    }

    #[test]
    fn workflow_validation() {
        assert!(valid_workflow("build_apk.yml"));
        assert!(valid_workflow("ci.YAML"));
        assert!(valid_workflow("12345"));
        assert!(!valid_workflow("../x.yml"));
        assert!(!valid_workflow("build"));
        assert!(!valid_workflow(".hidden.yml"));
        assert!(!valid_workflow("a/b.yml"));
    }

    #[test]
    fn branch_validation() {
        assert!(valid_branch("main"));
        assert!(valid_branch("feature/x-1.2"));
        assert!(!valid_branch("a..b"));
        assert!(!valid_branch("-rf"));
        assert!(!valid_branch("a b"));
        assert!(!valid_branch(""));
        assert!(!valid_branch("x/"));
    }

    #[test]
    fn id_and_inputs() {
        assert_eq!(parse_id(" 42 ").unwrap(), 42);
        assert!(parse_id("4x").is_err());
        assert!(parse_id("-1").is_err());
        let ok = parse_inputs(&["mode=release".into(), "n=3".into()]).unwrap();
        assert_eq!(ok[0], ("mode".into(), "release".into()));
        assert!(parse_inputs(&["noequals".into()]).is_err());
        assert!(parse_inputs(&["bad key=1".into()]).is_err());
        assert!(parse_inputs(&vec!["a=1".to_string(); 11]).is_err());
    }

    #[test]
    fn masks_tokens() {
        let t = "token ghp_abcDEF123_xyz ok github_pat_11AAA_bbb done Bearer abc.def-1 end";
        let m = mask_secrets(t);
        assert!(!m.contains("ghp_abcDEF123"));
        assert!(!m.contains("github_pat_11AAA"));
        assert!(!m.contains("abc.def-1"));
        assert!(m.contains("ok") && m.contains("done") && m.contains("end"));
        assert_eq!(mask_secrets("ghp_"), "ghp_"); // boş gövde: dokunma
        assert_eq!(mask_secrets("Türkçe çğ ✓"), "Türkçe çğ ✓");
    }

    #[test]
    fn tail_strips_timestamps_and_limits() {
        let log = "2026-10-28T08:00:00.1234567Z line one\n2026-10-28T08:00:01.0000000Z line two\nplain three";
        assert_eq!(tail_log(log, 2, 1000), "line two\nplain three");
        let long = "x".repeat(500);
        let t = tail_log(&long, 10, 100);
        assert!(t.starts_with('…') && t.chars().count() <= 101);
        assert_eq!(tail_log("", 5, 100), "");
    }

    #[test]
    fn repo_path_rules() {
        assert!(valid_repo_path("src/lib.rs"));
        assert!(valid_repo_path("flutter_app/test/a-b.dart"));
        assert!(!valid_repo_path(""));
        assert!(!valid_repo_path("/etc/passwd"));
        assert!(!valid_repo_path("../x"));
        assert!(!valid_repo_path("a//b"));
        assert!(!valid_repo_path("a/./b"));
        assert!(!valid_repo_path(".git/config"));
        assert!(!valid_repo_path("x/.git/config"));
        assert!(!valid_repo_path(".github/workflows/ci.yml"));
        assert!(!valid_repo_path("a b"));
        assert!(!valid_repo_path("dir/"));
    }

    #[test]
    fn read_paths_allow_dot_github() {
        assert!(valid_repo_path_read(".github/workflows/ci.yml"));
        assert!(valid_repo_path_read("src"));
        assert!(!valid_repo_path_read(".git/config"));
        assert!(!valid_repo_path_read("../x"));
        assert!(!valid_repo_path(".github/workflows/ci.yml"));
    }

    #[test]
    fn commit_message_rules() {
        assert!(valid_commit_message("fix: test"));
        assert!(valid_commit_message("a\nb"));
        assert!(!valid_commit_message("   "));
        assert!(!valid_commit_message("a\u{7}b"));
        assert!(!valid_commit_message(&"x".repeat(301)));
    }

    #[test]
    fn base64_matches_rfc4648() {
        assert_eq!(base64_encode(b""), "");
        assert_eq!(base64_encode(b"f"), "Zg==");
        assert_eq!(base64_encode(b"fo"), "Zm8=");
        assert_eq!(base64_encode(b"foo"), "Zm9v");
        assert_eq!(base64_encode(b"foob"), "Zm9vYg==");
        assert_eq!(base64_encode(b"foobar"), "Zm9vYmFy");
    }
}
