// ============================================================
// src/github/client.rs
//
// GitHub REST istemcisi (reqwest, rustls). Yalnızca Actions uçları +
// repo bağlantı testi. Hata mesajları token içermez.
// ============================================================

use std::time::Duration;

use serde_json::Value;

use super::GithubConfig;
use super::util;

const API_DEFAULT: &str = "https://api.github.com";

#[cfg(test)]
thread_local! {
    /// Yalnız testte: sahte sunucu adresi. Üretim derlemesinde YOK.
    pub(super) static TEST_API: std::cell::RefCell<Option<String>> =
        const { std::cell::RefCell::new(None) };
}

/// GitHub API tabanı. Üretimde SABİT: token bu adrese gönderilir, bu yüzden ortam
/// değişkeni/ayar ile DEĞİŞTİRİLEMEZ (token'ı başka bir sunucuya yönlendirme
/// yüzeyi olmasın). Yalnız testte (`TEST_API`) geçersiz kılınır.
pub(super) fn api() -> String {
    #[cfg(test)]
    if let Some(url) = TEST_API.with(|c| c.borrow().clone()) {
        return url;
    }
    API_DEFAULT.to_string()
}

pub(super) fn http() -> Result<reqwest::Client, String> {
    reqwest::Client::builder()
        .timeout(Duration::from_secs(25))
        .user_agent("mekanzeka-agent")
        .build()
        .map_err(|e| format!("HTTP istemcisi kurulamadı: {e}"))
}

pub(super) fn apply(rb: reqwest::RequestBuilder, cfg: &GithubConfig) -> reqwest::RequestBuilder {
    rb.bearer_auth(cfg.token())
        .header("Accept", "application/vnd.github+json")
        .header("X-GitHub-Api-Version", "2022-11-28")
}

pub(super) fn status_error(status: reqwest::StatusCode, body: &str) -> String {
    status_error_ra(status, body, None)
}

fn api_message(body: &str) -> String {
    let msg = serde_json::from_str::<Value>(body)
        .ok()
        .and_then(|v| {
            v.get("message")
                .and_then(|m| m.as_str())
                .map(str::to_string)
        })
        .unwrap_or_default();
    util::mask_secrets(&msg)
}

/// Hız sınırı mı? 429 her zaman; 403 yalnız GitHub mesajı "rate limit" diyorsa
/// (yetki eksikliği olan 403'ten AYRI tutulur: kullanıcı token'ı boşuna değiştirmesin).
pub(super) fn is_rate_limited(status: reqwest::StatusCode, body: &str) -> bool {
    status.as_u16() == 429
        || (status.as_u16() == 403 && api_message(body).to_lowercase().contains("rate limit"))
}

/// `Retry-After` (saniye biçimi) başlığı.
pub(super) fn retry_after_secs(headers: &reqwest::header::HeaderMap) -> Option<u64> {
    headers
        .get(reqwest::header::RETRY_AFTER)?
        .to_str()
        .ok()?
        .trim()
        .parse()
        .ok()
}

/// `status_error` + sunucunun bildirdiği bekleme süresi (varsa).
pub(super) fn status_error_ra(
    status: reqwest::StatusCode,
    body: &str,
    retry_after: Option<u64>,
) -> String {
    let msg = api_message(body);
    if is_rate_limited(status, body) {
        let wait = retry_after
            .map(|s| format!(" (yaklaşık {s} sn sonra)"))
            .unwrap_or_default();
        return format!(
            "GitHub {} — hız sınırı aşıldı; token/yetki sorunu DEĞİL, bekleyip yeniden dene{wait}: {msg}",
            status.as_u16()
        );
    }
    let hint = match status.as_u16() {
        401 => "Token geçersiz ya da süresi dolmuş",
        403 => "Yetki yok (token'a gerekli izin verildi mi? Actions/Contents/Pull requests)",
        404 => "Bulunamadı (repo adı ya da token'ın repo erişimi kontrol edilmeli)",
        422 => "İstek reddedildi (dal/workflow/inputs kontrol edilmeli)",
        _ => "GitHub isteği başarısız",
    };
    format!("GitHub {} — {hint}: {msg}", status.as_u16())
}

/// Geçici hata (bağlantı kopması, 5xx) için en fazla 3 deneme; yalnızca GET
/// (yan etkisiz) olduğundan tekrar güvenlidir.
const GET_ATTEMPTS: u32 = 3;

/// Sunucu bundan kısa bekleme isterse GET bir kez daha denenir.
const MAX_RETRY_AFTER_SECS: u64 = 5;

pub(super) async fn get_json(cfg: &GithubConfig, path: &str) -> Result<Value, String> {
    let mut last = String::new();
    for attempt in 1..=GET_ATTEMPTS {
        if attempt > 1 {
            tokio::time::sleep(Duration::from_secs(u64::from(attempt - 1))).await;
        }
        let resp = match apply(http()?.get(format!("{}{path}", api())), cfg)
            .send()
            .await
        {
            Ok(r) => r,
            Err(e) => {
                last = format!(
                    "GitHub'a ulaşılamadı: {}",
                    util::mask_secrets(&e.to_string())
                );
                continue;
            }
        };
        let status = resp.status();
        let ra = retry_after_secs(resp.headers());
        let body = match resp.text().await {
            Ok(b) => b,
            Err(e) => {
                last = format!("Yanıt okunamadı: {e}");
                continue;
            }
        };
        if is_rate_limited(status, &body) {
            // Kısa beklemeyle düzelecekse bir kez daha dene; uzunsa HEMEN bildir
            // (kullanıcıyı/ajanı dakikalarca bloklama).
            if attempt < GET_ATTEMPTS && ra.is_some_and(|s| s <= MAX_RETRY_AFTER_SECS) {
                tokio::time::sleep(Duration::from_secs(ra.unwrap_or(0))).await;
                last = status_error_ra(status, &body, ra);
                continue;
            }
            return Err(status_error_ra(status, &body, ra));
        }
        if status.is_server_error() && attempt < GET_ATTEMPTS {
            last = status_error(status, &body);
            continue;
        }
        if !status.is_success() {
            return Err(status_error(status, &body));
        }
        return serde_json::from_str(&body).map_err(|e| format!("Yanıt çözülemedi: {e}"));
    }
    Err(format!("{last} ({GET_ATTEMPTS} deneme)"))
}

pub(super) fn s<'a>(v: &'a Value, k: &str) -> &'a str {
    v.get(k).and_then(|x| x.as_str()).unwrap_or("")
}

/// Repo bağlantı testi → tek satır özet.
pub async fn test_connection(cfg: &GithubConfig) -> Result<String, String> {
    let v = get_json(cfg, &format!("/repos/{}", cfg.repo)).await?;
    let private = v.get("private").and_then(|x| x.as_bool()).unwrap_or(false);
    let branch = s(&v, "default_branch");
    let push = v
        .pointer("/permissions/push")
        .and_then(|x| x.as_bool())
        .unwrap_or(false);
    Ok(format!(
        "{} ({}), varsayılan dal: {branch}, yazma izni: {}",
        s(&v, "full_name"),
        if private { "özel" } else { "açık" },
        if push { "var" } else { "yok" }
    ))
}

pub async fn list_workflows(cfg: &GithubConfig) -> Result<String, String> {
    let v = get_json(
        cfg,
        &format!("/repos/{}/actions/workflows?per_page=30", cfg.repo),
    )
    .await?;
    let mut lines = Vec::new();
    for w in v
        .get("workflows")
        .and_then(|x| x.as_array())
        .into_iter()
        .flatten()
    {
        let file = s(w, "path").rsplit('/').next().unwrap_or("");
        lines.push(format!(
            "{file} | ad={} | durum={} | id={}",
            s(w, "name"),
            s(w, "state"),
            w.get("id").and_then(|x| x.as_u64()).unwrap_or(0)
        ));
    }
    if lines.is_empty() {
        return Ok("workflow bulunamadı".into());
    }
    Ok(lines.join("\n"))
}

fn run_line(r: &Value) -> String {
    format!(
        "run_id={} | #{} | {} | dal={} | durum={} | sonuç={} | olay={} | {}",
        r.get("id").and_then(|x| x.as_u64()).unwrap_or(0),
        r.get("run_number").and_then(|x| x.as_u64()).unwrap_or(0),
        s(r, "name"),
        s(r, "head_branch"),
        s(r, "status"),
        s(r, "conclusion"),
        s(r, "event"),
        s(r, "created_at")
    )
}

pub async fn list_runs(
    cfg: &GithubConfig,
    workflow: Option<&str>,
    branch: Option<&str>,
    limit: usize,
) -> Result<String, String> {
    let limit = limit.clamp(1, 20);
    let mut path = match workflow {
        Some(w) => format!(
            "/repos/{}/actions/workflows/{w}/runs?per_page={limit}",
            cfg.repo
        ),
        None => format!("/repos/{}/actions/runs?per_page={limit}", cfg.repo),
    };
    if let Some(b) = branch {
        path.push_str(&format!("&branch={b}"));
    }
    let v = get_json(cfg, &path).await?;
    let runs: Vec<String> = v
        .get("workflow_runs")
        .and_then(|x| x.as_array())
        .into_iter()
        .flatten()
        .map(run_line)
        .collect();
    if runs.is_empty() {
        return Ok("çalıştırma bulunamadı".into());
    }
    Ok(runs.join("\n"))
}

/// Çalıştırma özeti + işler ve adımları.
pub async fn run_status(cfg: &GithubConfig, run_id: u64) -> Result<String, String> {
    let r = get_json(cfg, &format!("/repos/{}/actions/runs/{run_id}", cfg.repo)).await?;
    let jobs = get_json(
        cfg,
        &format!("/repos/{}/actions/runs/{run_id}/jobs?per_page=30", cfg.repo),
    )
    .await?;
    let mut out = vec![run_line(&r), format!("url={}", s(&r, "html_url"))];
    for j in jobs
        .get("jobs")
        .and_then(|x| x.as_array())
        .into_iter()
        .flatten()
    {
        out.push(format!(
            "iş job_id={} | {} | durum={} | sonuç={}",
            j.get("id").and_then(|x| x.as_u64()).unwrap_or(0),
            s(j, "name"),
            s(j, "status"),
            s(j, "conclusion")
        ));
        for st in j
            .get("steps")
            .and_then(|x| x.as_array())
            .into_iter()
            .flatten()
        {
            let c = s(st, "conclusion");
            if c == "failure" || c == "cancelled" {
                out.push(format!(
                    "  adım #{} {} → {c}",
                    st.get("number").and_then(|x| x.as_u64()).unwrap_or(0),
                    s(st, "name")
                ));
            }
        }
    }
    Ok(out.join("\n"))
}

/// Başarısız işin (yoksa sonuncunun) log sonu.
pub async fn run_log(cfg: &GithubConfig, run_id: u64, max_lines: usize) -> Result<String, String> {
    let jobs = get_json(
        cfg,
        &format!("/repos/{}/actions/runs/{run_id}/jobs?per_page=30", cfg.repo),
    )
    .await?;
    let list: Vec<&Value> = jobs
        .get("jobs")
        .and_then(|x| x.as_array())
        .map(|a| a.iter().collect())
        .unwrap_or_default();
    let Some(job) = list
        .iter()
        .find(|j| s(j, "conclusion") == "failure")
        .or_else(|| list.last())
    else {
        return Err("Bu çalıştırmada iş bulunamadı".into());
    };
    let job_id = job.get("id").and_then(|x| x.as_u64()).unwrap_or(0);
    let resp = apply(
        http()?.get(format!(
            "{}/repos/{}/actions/jobs/{job_id}/logs",
            api(),
            cfg.repo
        )),
        cfg,
    )
    .send()
    .await
    .map_err(|e| format!("Log alınamadı: {}", util::mask_secrets(&e.to_string())))?;
    let status = resp.status();
    let bytes = resp
        .bytes()
        .await
        .map_err(|e| format!("Log okunamadı: {e}"))?;
    if !status.is_success() {
        return Err(status_error(status, &String::from_utf8_lossy(&bytes)));
    }
    // Yalnızca son 256 KB işlenir.
    let tail = if bytes.len() > 262_144 {
        &bytes[bytes.len() - 262_144..]
    } else {
        &bytes[..]
    };
    let text = String::from_utf8_lossy(tail);
    Ok(format!(
        "iş: {} (job_id={job_id}, sonuç={})\n{}",
        s(job, "name"),
        s(job, "conclusion"),
        util::tail_log(&text, max_lines, 6000)
    ))
}

/// Bu workflow + dal için en son `workflow_dispatch` çalıştırmasının id'si.
async fn latest_dispatch_run_id(cfg: &GithubConfig, workflow: &str, branch: &str) -> Option<u64> {
    let v = get_json(
        cfg,
        &format!(
            "/repos/{}/actions/workflows/{workflow}/runs?event=workflow_dispatch&branch={branch}&per_page=1",
            cfg.repo
        ),
    )
    .await
    .ok()?;
    v.get("workflow_runs")?
        .as_array()?
        .first()?
        .get("id")?
        .as_u64()
}

/// workflow_dispatch (204 beklenir). Başarılıysa yeni çalıştırmanın run_id'sini
/// yakalamaya çalışır (tetiklemeden önceki en yüksek id'den büyük olan).
pub async fn dispatch(
    cfg: &GithubConfig,
    workflow: &str,
    branch: &str,
    inputs: &[(String, String)],
) -> Result<String, String> {
    let baseline = latest_dispatch_run_id(cfg, workflow, branch)
        .await
        .unwrap_or(0);
    let mut body = serde_json::json!({ "ref": branch });
    if !inputs.is_empty() {
        let map: serde_json::Map<String, Value> = inputs
            .iter()
            .map(|(k, v)| (k.clone(), Value::String(v.clone())))
            .collect();
        body["inputs"] = Value::Object(map);
    }
    let resp = apply(
        http()?.post(format!(
            "{}/repos/{}/actions/workflows/{workflow}/dispatches",
            api(),
            cfg.repo
        )),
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
    if status.as_u16() != 204 {
        let text = resp.text().await.unwrap_or_default();
        return Err(status_error(status, &text));
    }
    // Yeni çalıştırmanın görünmesi birkaç saniye sürer.
    for _ in 0..6 {
        tokio::time::sleep(Duration::from_secs(2)).await;
        if let Some(id) = latest_dispatch_run_id(cfg, workflow, branch).await
            && id > baseline
        {
            return Ok(format!(
                "tetiklendi: {} workflow={workflow} dal={branch} run_id={id} (bitişi gh_run_wait ile bekle)",
                cfg.repo
            ));
        }
    }
    Ok(format!(
        "tetiklendi: {} workflow={workflow} dal={branch} (run_id henüz görünmüyor; birkaç saniye sonra gh_run_list çağır)",
        cfg.repo
    ))
}

/// Çalıştırma bitene ya da `max_secs` dolana kadar 5 sn aralıkla sorgular.
pub async fn wait_run(cfg: &GithubConfig, run_id: u64, max_secs: u64) -> Result<String, String> {
    let start = tokio::time::Instant::now();
    let limit = Duration::from_secs(max_secs);
    loop {
        let r = get_json(cfg, &format!("/repos/{}/actions/runs/{run_id}", cfg.repo)).await?;
        if s(&r, "status") == "completed" {
            let detail = run_status(cfg, run_id).await?;
            return Ok(format!("TAMAMLANDI\n{detail}"));
        }
        if start.elapsed() >= limit {
            return Ok(format!(
                "HÂLÂ ÇALIŞIYOR (durum={}), {} sn beklendi: {}\nBitmesi için gh_run_wait'i tekrar çağır.",
                s(&r, "status"),
                max_secs,
                run_line(&r)
            ));
        }
        tokio::time::sleep(Duration::from_secs(5)).await;
    }
}

/// Dosyayı `branch` dalına commit'ler (yoksa oluşturur, varsa günceller).
/// PUT yan etkili olduğundan yeniden denenmez. Döner: commit sha + bağlantı.
pub async fn put_file(
    cfg: &GithubConfig,
    repo_path: &str,
    branch: &str,
    message: &str,
    content: &[u8],
) -> Result<String, String> {
    // Korumalı dal savunması (2. katman): ad listesi atlansa bile varsayılan dala yazılmaz.
    let default = default_branch(cfg).await?;
    if default == branch {
        return Err(format!(
            "'{branch}' reponun varsayılan dalı; doğrudan commit yasak (ayrı bir dal kullan)"
        ));
    }
    // Dal yoksa varsayılan dalın ucundan oluşturulur (onay metninde belirtilir).
    let created = super::extras::ensure_branch(cfg, branch, &default).await?;
    let url = format!("{}/repos/{}/contents/{repo_path}", api(), cfg.repo);
    // Mevcut dosyanın sha'sı (güncelleme için şart); 404 → yeni dosya.
    let sha = match get_json(
        cfg,
        &format!("/repos/{}/contents/{repo_path}?ref={branch}", cfg.repo),
    )
    .await
    {
        Ok(v) => v.get("sha").and_then(|x| x.as_str()).map(str::to_string),
        Err(e) if e.starts_with("GitHub 404") => None,
        Err(e) => return Err(e),
    };
    let mut body = serde_json::json!({
        "message": message,
        "content": util::base64_encode(content),
        "branch": branch,
    });
    if let Some(sha) = &sha {
        body["sha"] = Value::String(sha.clone());
    }
    let resp = apply(http()?.put(url), cfg)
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
    let text = resp
        .text()
        .await
        .map_err(|e| format!("Yanıt okunamadı: {e}"))?;
    if !status.is_success() {
        return Err(status_error_ra(status, &text, ra));
    }
    let v: Value = serde_json::from_str(&text).unwrap_or(Value::Null);
    let commit = v.get("commit").unwrap_or(&Value::Null);
    let short: String = s(commit, "sha").chars().take(10).collect();
    Ok(format!(
        "{}{} {repo_path} @ {branch} commit={short} | {}\n\
         NOT: Bu commit CI'ı kendiliğinden başlatmayabilir (workflow yalnızca belirli \
         olaylarda çalışır). Sonucu görmek için gh_workflow_dispatch ile bu dalda \
         tetikle, sonra gh_run_wait kullan; ya da gh_pr_create ile PR aç.",
        if created { "(dal oluşturuldu) " } else { "" },
        if sha.is_some() {
            "GÜNCELLENDİ"
        } else {
            "OLUŞTURULDU"
        },
        s(commit, "html_url")
    ))
}

/// Repo dizinini listeler (`dir` boşsa kök). `branch` yoksa varsayılan dal.
pub async fn list_dir(
    cfg: &GithubConfig,
    dir: &str,
    branch: Option<&str>,
) -> Result<String, String> {
    let mut path = if dir.is_empty() {
        format!("/repos/{}/contents", cfg.repo)
    } else {
        format!("/repos/{}/contents/{dir}", cfg.repo)
    };
    if let Some(b) = branch {
        path.push_str(&format!("?ref={b}"));
    }
    let v = get_json(cfg, &path).await?;
    let Some(items) = v.as_array() else {
        return Ok(format!(
            "'{dir}' bir dosya ({} bayt); okumak için gh_file_get kullan",
            v.get("size").and_then(|x| x.as_u64()).unwrap_or(0)
        ));
    };
    let mut lines: Vec<String> = items
        .iter()
        .take(200)
        .map(|it| {
            if s(it, "type") == "dir" {
                format!("d {}/", s(it, "name"))
            } else {
                format!(
                    "f {} ({} bayt)",
                    s(it, "name"),
                    it.get("size").and_then(|x| x.as_u64()).unwrap_or(0)
                )
            }
        })
        .collect();
    if items.len() > 200 {
        lines.push(format!("… (+{} öğe daha)", items.len() - 200));
    }
    Ok(format!(
        "{}/{} ({} öğe)\n{}",
        cfg.repo,
        dir,
        items.len(),
        lines.join("\n")
    ))
}

/// Repo dosyasının ham baytları (en çok `max` bayt).
pub async fn get_file_bytes(
    cfg: &GithubConfig,
    path: &str,
    branch: Option<&str>,
    max: u64,
) -> Result<Vec<u8>, String> {
    let mut url = format!("{}/repos/{}/contents/{path}", api(), cfg.repo);
    if let Some(b) = branch {
        url.push_str(&format!("?ref={b}"));
    }
    let resp = http()?
        .get(url)
        .bearer_auth(cfg.token())
        .header("Accept", "application/vnd.github.raw")
        .header("X-GitHub-Api-Version", "2022-11-28")
        .send()
        .await
        .map_err(|e| {
            format!(
                "GitHub'a ulaşılamadı: {}",
                util::mask_secrets(&e.to_string())
            )
        })?;
    let status = resp.status();
    if !status.is_success() {
        let text = resp.text().await.unwrap_or_default();
        return Err(status_error(status, &text));
    }
    if resp.content_length().is_some_and(|n| n > max) {
        return Err(format!("dosya çok büyük (en çok {max} bayt)"));
    }
    let bytes = resp
        .bytes()
        .await
        .map_err(|e| format!("Yanıt okunamadı: {e}"))?;
    if bytes.len() as u64 > max {
        return Err(format!("dosya çok büyük (en çok {max} bayt)"));
    }
    Ok(bytes.to_vec())
}

/// Reponun varsayılan dalı (korumalı dal denetimi için).
pub async fn default_branch(cfg: &GithubConfig) -> Result<String, String> {
    let v = get_json(cfg, &format!("/repos/{}", cfg.repo)).await?;
    let b = s(&v, "default_branch");
    if b.is_empty() {
        return Err("varsayılan dal öğrenilemedi".into());
    }
    Ok(b.to_string())
}
