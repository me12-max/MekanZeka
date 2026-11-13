// ============================================================
// src/github/extras.rs
//
// Dal oluşturma ve "404 yardımı".
//   • ensure_branch — push edilecek dal yoksa varsayılan dalın ucundan açar
//     (kullanıcı onay ekranında "dal yoksa oluşturulur" notunu görür).
//   • hint_404 — 404'ü agent'ın kendi kendine düzeltebileceği biçime sokar:
//     "workflow yok" → mevcut workflow'lar, "dosya yok" → üst dizin içeriği.
// ============================================================

use super::GithubConfig;
use super::client::{
    api, apply, default_branch, get_json, http, list_dir, list_workflows, retry_after_secs, s,
    status_error_ra,
};
use super::util;

/// Dal varsa `Ok(false)`; yoksa `default` dalının ucundan oluşturur → `Ok(true)`.
pub async fn ensure_branch(
    cfg: &GithubConfig,
    branch: &str,
    default: &str,
) -> Result<bool, String> {
    match get_json(cfg, &format!("/repos/{}/git/ref/heads/{branch}", cfg.repo)).await {
        Ok(_) => return Ok(false),
        Err(e) if e.starts_with("GitHub 404") => {}
        Err(e) => return Err(e),
    }
    let base = get_json(cfg, &format!("/repos/{}/git/ref/heads/{default}", cfg.repo)).await?;
    let sha = base
        .get("object")
        .map(|o| s(o, "sha"))
        .filter(|x| !x.is_empty())
        .ok_or("varsayılan dalın sha'sı alınamadı")?;
    let body = serde_json::json!({ "ref": format!("refs/heads/{branch}"), "sha": sha });
    let resp = apply(
        http()?.post(format!("{}/repos/{}/git/refs", api(), cfg.repo)),
        cfg,
    )
    .json(&body)
    .send()
    .await
    .map_err(|e| {
        format!(
            "GitHub'a ulaşılamadı: {}",
            util::mask_secrets(&e.to_string())
        )
    })?;
    let status = resp.status();
    let ra = retry_after_secs(resp.headers());
    if status.as_u16() != 201 {
        let text = resp.text().await.unwrap_or_default();
        return Err(format!(
            "dal oluşturulamadı: {}",
            status_error_ra(status, &text, ra)
        ));
    }
    Ok(true)
}

/// `head` dalından reponun varsayılan dalına PR açar. Döner: "PR #n: url".
/// Birleştirme (merge) BİLEREK yoktur; onu insan yapar.
pub async fn create_pr(
    cfg: &GithubConfig,
    head: &str,
    title: &str,
    body: &str,
) -> Result<String, String> {
    let base = default_branch(cfg).await?;
    if head == base {
        return Err(format!(
            "'{head}' zaten varsayılan dal; PR için ayrı bir dal gerekir"
        ));
    }
    let payload = serde_json::json!({
        "title": title,
        "head": head,
        "base": base,
        "body": body,
    });
    let resp = apply(
        http()?.post(format!("{}/repos/{}/pulls", api(), cfg.repo)),
        cfg,
    )
    .json(&payload)
    .send()
    .await
    .map_err(|e| {
        format!(
            "GitHub'a ulaşılamadı: {}",
            util::mask_secrets(&e.to_string())
        )
    })?;
    let status = resp.status();
    let ra = retry_after_secs(resp.headers());
    let text = resp
        .text()
        .await
        .map_err(|e| format!("Yanıt okunamadı: {e}"))?;
    if status.as_u16() != 201 {
        return Err(status_error_ra(status, &text, ra));
    }
    let v: serde_json::Value = serde_json::from_str(&text).unwrap_or(serde_json::Value::Null);
    Ok(format!(
        "PR #{}: {} ({head} → {base})",
        v.get("number").and_then(|n| n.as_u64()).unwrap_or(0),
        s(&v, "html_url")
    ))
}

fn parent_dir(path: &str) -> &str {
    path.rsplit_once('/').map(|(p, _)| p).unwrap_or("")
}

/// 404 hatasına, düzeltmeye yarayan bağlamı ekler (başka hatalara dokunmaz).
/// `workflow`: sorgulanan workflow dosyası; `repo_path`: sorgulanan repo yolu.
pub async fn hint_404(
    cfg: &GithubConfig,
    err: String,
    workflow: Option<&str>,
    repo_path: Option<&str>,
) -> String {
    if !err.starts_with("GitHub 404") {
        return err;
    }
    let mut out = err;
    if let Some(w) = workflow {
        out.push_str(&format!(
            "\nİPUCU: '{w}' adlı workflow bu repoda yok. Kullanıcının söylediği ad dosya adıyla \
             aynı olmayabilir; aşağıdaki gerçek workflow'lardan birini kullan ya da workflow \
             vermeden çağır.\n"
        ));
        if let Ok(list) = list_workflows(cfg).await {
            out.push_str(&list.chars().take(800).collect::<String>());
        }
    } else if let Some(p) = repo_path {
        out.push_str(&format!(
            "\nİPUCU: '{p}' repoda yok (ya da dal yanlış). Üst dizin içeriği:\n"
        ));
        match list_dir(cfg, parent_dir(p), None).await {
            Ok(l) => out.push_str(&l.chars().take(800).collect::<String>()),
            Err(_) => out.push_str("(üst dizin okunamadı; gh_repo_ls ile kökten bak)"),
        }
    }
    out
}

// ── Çok dosyalı TEK commit (Git Data API) ─────────────────────────────

/// Tek commit'te en çok dosya / toplam bayt (aşırı büyük toplu yazmaya karşı).
pub const MAX_COMMIT_FILES: usize = 20;
pub const MAX_COMMIT_BYTES: usize = 1024 * 1024;

/// Yan etkili JSON isteği (yeniden DENENMEZ). Başarıda yanıt gövdesini döner.
async fn send_json(
    cfg: &GithubConfig,
    method: reqwest::Method,
    path: &str,
    body: &serde_json::Value,
) -> Result<serde_json::Value, String> {
    let resp = apply(http()?.request(method, format!("{}{path}", api())), cfg)
        .json(body)
        .send()
        .await
        .map_err(|e| {
            format!(
                "GitHub'a ulaşılamadı: {}",
                util::mask_secrets(&e.to_string())
            )
        })?;
    let status = resp.status();
    let ra = retry_after_secs(resp.headers());
    let text = resp
        .text()
        .await
        .map_err(|e| format!("Yanıt okunamadı: {e}"))?;
    if !status.is_success() {
        return Err(status_error_ra(status, &text, ra));
    }
    serde_json::from_str(&text).map_err(|e| format!("Yanıt çözülemedi: {e}"))
}

/// `files` içindeki TÜM dosyaları `branch` dalına TEK commit olarak yazar:
/// blob'lar → tree (mevcut dalın tree'si üzerine) → commit → dal ucunu ilerlet.
///
/// Atomiklik: dal ucu yalnızca en sonda, `force=false` ile ilerletilir. Ara adımda
/// hata olursa dal DEĞİŞMEZ (yetim blob/tree GitHub'da zararsızdır). Dal ucu bu
/// arada başkası tarafından ilerletildiyse PATCH reddedilir → "çakışma" hatası.
///
/// Savunma (2. katman; araç katmanı ayrıca doğrular): varsayılan dala yazma,
/// geçersiz/hassas yol, yinelenen yol, sayı/boyut sınırı hepsi AĞA ÇIKMADAN reddedilir.
pub async fn commit_files(
    cfg: &GithubConfig,
    branch: &str,
    message: &str,
    files: &[(String, Vec<u8>)],
) -> Result<String, String> {
    if files.is_empty() {
        return Err("commit için dosya yok".into());
    }
    if files.len() > MAX_COMMIT_FILES {
        return Err(format!(
            "tek commit'te en çok {MAX_COMMIT_FILES} dosya (verilen: {})",
            files.len()
        ));
    }
    let total: usize = files.iter().map(|(_, b)| b.len()).sum();
    if total > MAX_COMMIT_BYTES {
        return Err(format!(
            "toplam boyut çok büyük ({total} bayt, en çok {MAX_COMMIT_BYTES})"
        ));
    }
    let mut seen = std::collections::HashSet::new();
    for (path, _) in files {
        if !util::valid_repo_path(path) || super::guard::is_sensitive_path(path) {
            return Err(format!("geçersiz ya da hassas repo yolu '{path}'"));
        }
        if !seen.insert(path.as_str()) {
            return Err(format!("yinelenen repo yolu '{path}'"));
        }
    }
    if !util::valid_branch(branch) || super::guard::is_protected_branch(branch) {
        return Err(format!("'{branch}' dalına commit yasak"));
    }
    if !util::valid_commit_message(message) {
        return Err("commit mesajı 1-300 karakter olmalı".into());
    }

    let default = default_branch(cfg).await?;
    if default == branch {
        return Err(format!(
            "'{branch}' reponun varsayılan dalı; doğrudan commit yasak (ayrı bir dal kullan)"
        ));
    }
    let created = ensure_branch(cfg, branch, &default).await?;

    let repo = &cfg.repo;
    let head = get_json(cfg, &format!("/repos/{repo}/git/ref/heads/{branch}")).await?;
    let head_sha = head
        .get("object")
        .map(|o| s(o, "sha"))
        .filter(|x| !x.is_empty())
        .ok_or("dal ucunun sha'sı alınamadı")?
        .to_string();
    let head_commit = get_json(cfg, &format!("/repos/{repo}/git/commits/{head_sha}")).await?;
    let base_tree = head_commit
        .get("tree")
        .map(|t| s(t, "sha"))
        .filter(|x| !x.is_empty())
        .ok_or("dalın tree sha'sı alınamadı")?
        .to_string();

    let mut entries = Vec::with_capacity(files.len());
    for (path, bytes) in files {
        let blob = send_json(
            cfg,
            reqwest::Method::POST,
            &format!("/repos/{repo}/git/blobs"),
            &serde_json::json!({ "content": util::base64_encode(bytes), "encoding": "base64" }),
        )
        .await
        .map_err(|e| format!("blob oluşturulamadı ({path}): {e}"))?;
        let sha = s(&blob, "sha");
        if sha.is_empty() {
            return Err(format!("blob sha'sı alınamadı ({path})"));
        }
        entries.push(serde_json::json!({
            "path": path, "mode": "100644", "type": "blob", "sha": sha
        }));
    }

    let tree = send_json(
        cfg,
        reqwest::Method::POST,
        &format!("/repos/{repo}/git/trees"),
        &serde_json::json!({ "base_tree": base_tree, "tree": entries }),
    )
    .await
    .map_err(|e| format!("tree oluşturulamadı: {e}"))?;
    let tree_sha = s(&tree, "sha");
    if tree_sha.is_empty() {
        return Err("tree sha'sı alınamadı".into());
    }

    let commit = send_json(
        cfg,
        reqwest::Method::POST,
        &format!("/repos/{repo}/git/commits"),
        &serde_json::json!({ "message": message, "tree": tree_sha, "parents": [head_sha] }),
    )
    .await
    .map_err(|e| format!("commit oluşturulamadı: {e}"))?;
    let commit_sha = s(&commit, "sha").to_string();
    if commit_sha.is_empty() {
        return Err("commit sha'sı alınamadı".into());
    }

    // Dal ucu EN SONDA ve force=false ile ilerletilir.
    send_json(
        cfg,
        reqwest::Method::PATCH,
        &format!("/repos/{repo}/git/refs/heads/{branch}"),
        &serde_json::json!({ "sha": commit_sha, "force": false }),
    )
    .await
    .map_err(|e| {
        format!("dal ilerletilemedi (başka bir commit araya girmiş olabilir; yeniden dene): {e}")
    })?;

    let short: String = commit_sha.chars().take(10).collect();
    Ok(format!(
        "{}{} dosya TEK commit'te yazıldı @ {branch} commit={short} | {}",
        if created { "(dal oluşturuldu) " } else { "" },
        files.len(),
        s(&commit, "html_url")
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parent_dir_cases() {
        assert_eq!(parent_dir("a/b/c.ts"), "a/b");
        assert_eq!(parent_dir("c.ts"), "");
    }
}
