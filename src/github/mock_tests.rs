// ============================================================
// src/github/mock_tests.rs
//
// GitHub commit/PR akışının AĞSIZ testleri: yerel sahte sunucu.
//
// Gerçek GitHub'a, token'a ya da Actions kotasına ihtiyaç yok. İstemcinin
// (client/extras) gerçekten ne GÖNDERDİĞİNİ doğrular: istek sırası, gövde,
// başlıklar, korumalı dal savunması, hata eşlemesi ve token'ın hiçbir hata
// metnine sızmaması.
//
// Sunucu elle yazılmış minimal HTTP/1.1 (ek bağımlılık yok). API tabanı yalnız
// testte `client::TEST_API` ile değiştirilir; üretimde sabittir.
// ============================================================

use std::collections::HashMap;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};

use serde_json::Value;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;

use super::GithubConfig;
use super::client::{TEST_API, default_branch, put_file};
use super::extras::create_pr;
use super::util;

pub(crate) const TOKEN: &str = "ghp_0123456789abcdefghijKLMNOPQR";

#[derive(Debug, Clone)]
pub(crate) struct Req {
    method: String,
    /// Sorgu dizesi DAHİL ("/repos/o/r/contents/a.rs?ref=feat").
    target: String,
    headers: HashMap<String, String>,
    body: String,
}

impl Req {
    pub(crate) fn method(&self) -> &str {
        &self.method
    }
    pub(crate) fn path(&self) -> &str {
        self.target.split('?').next().unwrap_or("")
    }
    pub(crate) fn json(&self) -> Value {
        serde_json::from_str(&self.body).unwrap_or(Value::Null)
    }
}

pub(crate) struct Mock {
    log: Arc<Mutex<Vec<Req>>>,
}

impl Mock {
    pub(crate) fn requests(&self) -> Vec<Req> {
        self.log.lock().unwrap().clone()
    }
    pub(crate) fn find(&self, method: &str, path: &str) -> Option<Req> {
        self.requests()
            .into_iter()
            .find(|r| r.method == method && r.path() == path)
    }
    pub(crate) fn count(&self, method: &str) -> usize {
        self.requests()
            .iter()
            .filter(|r| r.method == method)
            .count()
    }
}

fn reason(code: u16) -> &'static str {
    match code {
        200 => "OK",
        201 => "Created",
        403 => "Forbidden",
        429 => "Too Many Requests",
        404 => "Not Found",
        422 => "Unprocessable Entity",
        502 => "Bad Gateway",
        _ => "Status",
    }
}

async fn read_request(sock: &mut tokio::net::TcpStream) -> Option<Req> {
    let mut buf: Vec<u8> = Vec::new();
    let mut chunk = [0u8; 4096];
    let header_end = loop {
        if let Some(i) = buf.windows(4).position(|w| w == b"\r\n\r\n") {
            break i;
        }
        let n = sock.read(&mut chunk).await.ok()?;
        if n == 0 {
            return None;
        }
        buf.extend_from_slice(&chunk[..n]);
    };
    let head = String::from_utf8_lossy(&buf[..header_end]).to_string();
    let mut lines = head.split("\r\n");
    let mut first = lines.next()?.split_whitespace();
    let method = first.next()?.to_string();
    let target = first.next()?.to_string();
    let mut headers = HashMap::new();
    for l in lines {
        if let Some((k, v)) = l.split_once(':') {
            headers.insert(k.trim().to_ascii_lowercase(), v.trim().to_string());
        }
    }
    let len: usize = headers
        .get("content-length")
        .and_then(|v| v.parse().ok())
        .unwrap_or(0);
    let mut body = buf[header_end + 4..].to_vec();
    while body.len() < len {
        let n = sock.read(&mut chunk).await.ok()?;
        if n == 0 {
            break;
        }
        body.extend_from_slice(&chunk[..n]);
    }
    Some(Req {
        method,
        target,
        headers,
        body: String::from_utf8_lossy(&body).to_string(),
    })
}

/// Sahte sunucuyu başlatır ve bu İŞ PARÇACIĞI için API tabanını ona çevirir.
pub(crate) async fn start(handler: impl Fn(&Req) -> (u16, String) + Send + Sync + 'static) -> Mock {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    TEST_API.with(|c| *c.borrow_mut() = Some(format!("http://{addr}")));
    let log = Arc::new(Mutex::new(Vec::new()));
    let handler = Arc::new(handler);
    let log2 = Arc::clone(&log);
    tokio::spawn(async move {
        loop {
            let Ok((mut sock, _)) = listener.accept().await else {
                return;
            };
            let handler = Arc::clone(&handler);
            let log = Arc::clone(&log2);
            tokio::spawn(async move {
                let Some(req) = read_request(&mut sock).await else {
                    return;
                };
                log.lock().unwrap().push(req.clone());
                let (code, body) = handler(&req);
                // Test sözleşmesi: gövdede `"_retry_after": N` varsa yanıta
                // `Retry-After: N` başlığı eklenir (işleyici başlık döndürmez).
                let extra = serde_json::from_str::<Value>(&body)
                    .ok()
                    .and_then(|v| v.get("_retry_after").and_then(Value::as_u64))
                    .map(|n| format!("Retry-After: {n}\r\n"))
                    .unwrap_or_default();
                let resp = format!(
                    "HTTP/1.1 {code} {}\r\nContent-Type: application/json\r\n{extra}\
                     Content-Length: {}\r\nConnection: close\r\n\r\n{body}",
                    reason(code),
                    body.len()
                );
                let _ = sock.write_all(resp.as_bytes()).await;
                let _ = sock.shutdown().await;
            });
        }
    });
    Mock { log }
}

fn cfg() -> GithubConfig {
    GithubConfig {
        repo: "o/r".into(),
        token: TOKEN.into(),
        allowed_branches: vec!["feat".into()],
    }
}

fn ok(body: &str) -> (u16, String) {
    (200, body.to_string())
}

fn not_found() -> (u16, String) {
    (404, r#"{"message":"Not Found"}"#.to_string())
}

/// Dal VAR/YOK ve dosya VAR/YOK senaryolarını tek yönlendiriciyle kurar.
pub(crate) fn repo_router(
    branch_exists: bool,
    existing_sha: Option<&'static str>,
) -> impl Fn(&Req) -> (u16, String) + Send + Sync + 'static {
    move |r: &Req| match (r.method.as_str(), r.path()) {
        ("GET", "/repos/o/r") => ok(r#"{"default_branch":"main"}"#),
        ("GET", "/repos/o/r/git/ref/heads/feat") => {
            if branch_exists {
                ok(r#"{"object":{"sha":"abc123"}}"#)
            } else {
                not_found()
            }
        }
        ("GET", "/repos/o/r/git/ref/heads/main") => ok(r#"{"object":{"sha":"abc123"}}"#),
        ("POST", "/repos/o/r/git/refs") => (201, "{}".into()),
        ("GET", "/repos/o/r/contents/src/a.rs") => match existing_sha {
            Some(sha) => ok(&format!(r#"{{"sha":"{sha}"}}"#)),
            None => not_found(),
        },
        ("PUT", "/repos/o/r/contents/src/a.rs") => (
            201,
            r#"{"commit":{"sha":"1234567890abcdef","html_url":"https://x/c"}}"#.into(),
        ),
        ("POST", "/repos/o/r/pulls") => {
            (201, r#"{"number":7,"html_url":"https://x/pull/7"}"#.into())
        }
        _ => (500, r#"{"message":"beklenmeyen istek"}"#.into()),
    }
}

// ── put_file ─────────────────────────────────────────────────

#[tokio::test]
async fn push_new_file_creates_branch_then_commits_with_correct_payload() {
    let mock = start(repo_router(false, None)).await;
    let out = put_file(&cfg(), "src/a.rs", "feat", "ilk commit", b"merhaba")
        .await
        .expect("push başarılı olmalı");

    assert!(out.contains("(dal oluşturuldu)"), "{out}");
    assert!(out.contains("OLUŞTURULDU"), "{out}");
    assert!(out.contains("commit=1234567890"), "{out}");

    // Dal, varsayılan dalın ucundan açıldı.
    let refs = mock
        .find("POST", "/repos/o/r/git/refs")
        .expect("dal isteği yok");
    assert_eq!(refs.json()["ref"], "refs/heads/feat");
    assert_eq!(refs.json()["sha"], "abc123");

    // Commit gövdesi: base64 içerik, dal, mesaj; YENİ dosyada `sha` YOK.
    let put = mock
        .find("PUT", "/repos/o/r/contents/src/a.rs")
        .expect("PUT yok");
    let b = put.json();
    assert_eq!(b["content"], util::base64_encode(b"merhaba"));
    assert_eq!(b["branch"], "feat");
    assert_eq!(b["message"], "ilk commit");
    assert!(b.get("sha").is_none(), "yeni dosyada sha gönderilmemeli");

    // Kimlik doğrulama + API başlıkları.
    assert_eq!(put.headers["authorization"], format!("Bearer {TOKEN}"));
    assert!(put.headers["accept"].contains("github+json"));
    assert_eq!(put.headers["x-github-api-version"], "2022-11-28");
    assert_eq!(put.headers["user-agent"], "mekanzeka-agent");

    // Sıra: önce varsayılan dal sorgusu, en son PUT.
    let seq: Vec<String> = mock
        .requests()
        .iter()
        .map(|r| format!("{} {}", r.method, r.path()))
        .collect();
    assert_eq!(seq.first().unwrap(), "GET /repos/o/r");
    assert_eq!(seq.last().unwrap(), "PUT /repos/o/r/contents/src/a.rs");
}

#[tokio::test]
async fn push_existing_file_updates_with_blob_sha_and_does_not_recreate_branch() {
    let mock = start(repo_router(true, Some("eskisha"))).await;
    let out = put_file(&cfg(), "src/a.rs", "feat", "güncelle", b"yeni")
        .await
        .unwrap();

    assert!(out.contains("GÜNCELLENDİ"), "{out}");
    assert!(!out.contains("(dal oluşturuldu)"), "{out}");
    let put = mock.find("PUT", "/repos/o/r/contents/src/a.rs").unwrap();
    assert_eq!(put.json()["sha"], "eskisha", "güncellemede mevcut sha şart");
    assert!(
        mock.find("POST", "/repos/o/r/git/refs").is_none(),
        "dal yeniden açıldı"
    );
}

#[tokio::test]
async fn push_to_default_branch_is_refused_before_any_write() {
    let mock = start(repo_router(true, None)).await;
    let err = put_file(&cfg(), "src/a.rs", "main", "x", b"x")
        .await
        .expect_err("varsayılan dala yazılmamalı");
    assert!(err.contains("varsayılan dalı"), "{err}");
    assert_eq!(mock.count("PUT"), 0, "PUT gönderildi");
    assert_eq!(mock.count("POST"), 0, "POST gönderildi");
}

#[tokio::test]
async fn push_error_masks_secrets_from_server_message_and_never_leaks_token() {
    let mock = start(|r: &Req| match (r.method.as_str(), r.path()) {
        ("GET", "/repos/o/r") => ok(r#"{"default_branch":"main"}"#),
        ("GET", "/repos/o/r/git/ref/heads/feat") => ok(r#"{"object":{"sha":"a"}}"#),
        ("GET", "/repos/o/r/contents/src/a.rs") => not_found(),
        ("PUT", _) => (
            422,
            r#"{"message":"hatalı ghp_SIZANSECRETSECRET1234 değer"}"#.into(),
        ),
        _ => (500, "{}".into()),
    })
    .await;
    let err = put_file(&cfg(), "src/a.rs", "feat", "m", b"x")
        .await
        .unwrap_err();
    assert!(err.contains("422"), "{err}");
    assert!(
        !err.contains("SIZANSECRET"),
        "sunucu mesajındaki sır maskelenmedi: {err}"
    );
    assert!(!err.contains(TOKEN), "token sızdı: {err}");
    assert_eq!(mock.count("PUT"), 1, "PUT yeniden denenmemeli (yan etkili)");
}

// ── create_pr ────────────────────────────────────────────────

#[tokio::test]
async fn pr_is_opened_from_head_to_default_branch_with_title_and_body() {
    let mock = start(repo_router(true, None)).await;
    let out = create_pr(&cfg(), "feat", "Başlık", "Gövde metni")
        .await
        .unwrap();
    assert_eq!(out, "PR #7: https://x/pull/7 (feat → main)");

    let pr = mock.find("POST", "/repos/o/r/pulls").unwrap();
    let b = pr.json();
    assert_eq!(b["title"], "Başlık");
    assert_eq!(b["head"], "feat");
    assert_eq!(b["base"], "main");
    assert_eq!(b["body"], "Gövde metni");
    assert_eq!(pr.headers["authorization"], format!("Bearer {TOKEN}"));
    // Birleştirme (merge) ucu hiç çağrılmamalı.
    assert!(
        mock.requests().iter().all(|r| !r.path().contains("/merge")),
        "merge çağrıldı"
    );
}

#[tokio::test]
async fn pr_from_default_branch_is_refused_without_post() {
    let mock = start(repo_router(true, None)).await;
    let err = create_pr(&cfg(), "main", "t", "b").await.unwrap_err();
    assert!(err.contains("varsayılan dal"), "{err}");
    assert_eq!(mock.count("POST"), 0);
}

#[tokio::test]
async fn pr_api_error_is_reported_with_hint_and_without_token() {
    let _mock = start(|r: &Req| match (r.method.as_str(), r.path()) {
        ("GET", "/repos/o/r") => ok(r#"{"default_branch":"main"}"#),
        ("POST", "/repos/o/r/pulls") => (
            422,
            r#"{"message":"A pull request already exists for o:feat."}"#.into(),
        ),
        _ => (500, "{}".into()),
    })
    .await;
    let err = create_pr(&cfg(), "feat", "t", "b").await.unwrap_err();
    assert!(err.contains("422"), "{err}");
    assert!(err.contains("already exists"), "{err}");
    assert!(!err.contains(TOKEN), "{err}");
}

// ── ağ davranışı ─────────────────────────────────────────────

#[tokio::test]
async fn get_retries_transient_5xx_then_succeeds() {
    let calls = Arc::new(AtomicUsize::new(0));
    let c2 = Arc::clone(&calls);
    let _mock = start(move |r: &Req| {
        if r.path() == "/repos/o/r" && c2.fetch_add(1, Ordering::SeqCst) == 0 {
            (502, r#"{"message":"bad gateway"}"#.into())
        } else {
            ok(r#"{"default_branch":"main"}"#)
        }
    })
    .await;
    assert_eq!(default_branch(&cfg()).await.unwrap(), "main");
    assert_eq!(
        calls.load(Ordering::SeqCst),
        2,
        "tam bir yeniden deneme beklenirdi"
    );
}

#[tokio::test]
async fn unreachable_server_error_never_contains_token() {
    // Kapalı bir porta işaret et.
    let l = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = l.local_addr().unwrap();
    drop(l);
    TEST_API.with(|c| *c.borrow_mut() = Some(format!("http://{addr}")));
    let err = default_branch(&cfg()).await.unwrap_err();
    assert!(err.contains("ulaşılamadı"), "{err}");
    assert!(!err.contains(TOKEN), "{err}");
}

// ── commit_files (Git Data API, tek commit) ──────────────────────────

pub(crate) fn git_data_router(
    patch_status: u16,
) -> impl Fn(&Req) -> (u16, String) + Send + Sync + 'static {
    let n = Arc::new(AtomicUsize::new(0));
    move |r: &Req| match (r.method.as_str(), r.path()) {
        ("GET", "/repos/o/r") => ok(r#"{"default_branch":"main"}"#),
        ("GET", "/repos/o/r/git/ref/heads/feat") => ok(r#"{"object":{"sha":"headsha"}}"#),
        ("GET", "/repos/o/r/git/commits/headsha") => ok(r#"{"tree":{"sha":"basetree"}}"#),
        ("POST", "/repos/o/r/git/blobs") => {
            let i = n.fetch_add(1, Ordering::SeqCst);
            (201, format!(r#"{{"sha":"blob{i}"}}"#))
        }
        ("POST", "/repos/o/r/git/trees") => (201, r#"{"sha":"newtree"}"#.into()),
        ("POST", "/repos/o/r/git/commits") => (
            201,
            r#"{"sha":"newcommit123456","html_url":"https://x/c"}"#.into(),
        ),
        ("PATCH", "/repos/o/r/git/refs/heads/feat") => (
            patch_status,
            r#"{"message":"Update is not a fast forward"}"#.into(),
        ),
        _ => (500, r#"{"message":"beklenmeyen istek"}"#.into()),
    }
}

pub(crate) fn two_files() -> Vec<(String, Vec<u8>)> {
    vec![
        ("src/a.rs".to_string(), b"fn a() {}\n".to_vec()),
        ("docs/b.md".to_string(), b"# b\n".to_vec()),
    ]
}

#[tokio::test]
async fn multi_file_change_becomes_one_commit_with_correct_graph() {
    let mock = start(git_data_router(200)).await;
    let out = super::extras::commit_files(&cfg(), "feat", "iki dosya", &two_files())
        .await
        .expect("commit başarılı olmalı");
    assert!(out.contains("2 dosya TEK commit"), "{out}");
    assert!(out.contains("commit=newcommit1"), "{out}");

    // Dosya başına blob, ama YALNIZ BİR tree ve BİR commit.
    let reqs = mock.requests();
    let n = |m: &str, p: &str| {
        reqs.iter()
            .filter(|r| r.method == m && r.path() == p)
            .count()
    };
    assert_eq!(n("POST", "/repos/o/r/git/blobs"), 2);
    assert_eq!(n("POST", "/repos/o/r/git/trees"), 1);
    assert_eq!(n("POST", "/repos/o/r/git/commits"), 1);
    assert_eq!(n("PATCH", "/repos/o/r/git/refs/heads/feat"), 1);
    assert_eq!(mock.count("PUT"), 0, "Contents API kullanılmamalı");

    let blob0 = reqs
        .iter()
        .find(|r| r.path().ends_with("/git/blobs"))
        .unwrap();
    assert_eq!(blob0.json()["encoding"], "base64");
    assert_eq!(blob0.json()["content"], util::base64_encode(b"fn a() {}\n"));

    let tree = mock.find("POST", "/repos/o/r/git/trees").unwrap().json();
    assert_eq!(tree["base_tree"], "basetree");
    assert_eq!(tree["tree"][0]["path"], "src/a.rs");
    assert_eq!(tree["tree"][0]["sha"], "blob0");
    assert_eq!(tree["tree"][1]["path"], "docs/b.md");
    assert_eq!(tree["tree"][1]["mode"], "100644");

    let commit = mock.find("POST", "/repos/o/r/git/commits").unwrap().json();
    assert_eq!(commit["tree"], "newtree");
    assert_eq!(commit["parents"][0], "headsha");
    assert_eq!(commit["message"], "iki dosya");

    // Dal ucu EN SON istek ve force=false.
    let last = reqs.last().unwrap();
    assert_eq!(
        (last.method.as_str(), last.path()),
        ("PATCH", "/repos/o/r/git/refs/heads/feat")
    );
    assert_eq!(last.json()["sha"], "newcommit123456");
    assert_eq!(last.json()["force"], false);
}

#[tokio::test]
async fn fast_forward_conflict_is_reported_and_not_retried() {
    let mock = start(git_data_router(422)).await;
    let err = super::extras::commit_files(&cfg(), "feat", "m", &two_files())
        .await
        .unwrap_err();
    assert!(err.contains("dal ilerletilemedi"), "{err}");
    assert!(err.contains("not a fast forward"), "{err}");
    assert!(!err.contains(TOKEN), "{err}");
    assert_eq!(mock.count("PATCH"), 1, "PATCH yeniden denenmemeli");
}

#[tokio::test]
async fn commit_files_rejects_bad_input_before_any_request() {
    let mock = start(git_data_router(200)).await;
    let f = two_files();
    let big = vec![("src/x.bin".to_string(), vec![b'a'; 1024 * 1024 + 1])];
    let many: Vec<(String, Vec<u8>)> = (0..21)
        .map(|i| (format!("src/f{i}.rs"), b"x".to_vec()))
        .collect();
    let dup = vec![
        ("src/a.rs".to_string(), b"1".to_vec()),
        ("src/a.rs".to_string(), b"2".to_vec()),
    ];
    let ci = vec![(".github/workflows/ci.yml".to_string(), b"x".to_vec())];
    let env = vec![("src/.env".to_string(), b"x".to_vec())];
    let esc = vec![("../x.rs".to_string(), b"x".to_vec())];
    let c = cfg();
    for (branch, files) in [
        ("main", &f),
        ("feat", &Vec::new()),
        ("feat", &big),
        ("feat", &many),
        ("feat", &dup),
        ("feat", &ci),
        ("feat", &env),
        ("feat", &esc),
    ] {
        let r = super::extras::commit_files(&c, branch, "m", files).await;
        assert!(r.is_err(), "{branch} {files:?}");
    }
    assert!(
        mock.requests().is_empty(),
        "reddedilen girdi ağa çıktı: {:?}",
        mock.requests()
    );
}

// ── hız sınırı / yetki hatası ayrımı ─────────────────────────────────

#[tokio::test]
async fn rate_limit_403_is_distinguished_from_permission_403_and_long_wait_is_not_retried() {
    let mock = start(|_r: &Req| {
        (
            403,
            r#"{"message":"API rate limit exceeded for user","_retry_after":120}"#.into(),
        )
    })
    .await;
    let err = default_branch(&cfg()).await.unwrap_err();
    assert!(err.contains("hız sınırı"), "{err}");
    assert!(err.contains("120 sn"), "{err}");
    assert!(!err.contains("Yetki yok"), "yetki hatasıyla karıştı: {err}");
    assert!(!err.contains(TOKEN), "{err}");
    assert_eq!(mock.requests().len(), 1, "uzun bekleme yeniden denenmemeli");
}

#[tokio::test]
async fn permission_403_gives_permission_hint_not_rate_limit() {
    let _mock = start(|_r: &Req| {
        (
            403,
            r#"{"message":"Resource not accessible by personal access token"}"#.into(),
        )
    })
    .await;
    let err = default_branch(&cfg()).await.unwrap_err();
    assert!(err.contains("Yetki yok"), "{err}");
    assert!(!err.contains("hız sınırı"), "{err}");
}

#[tokio::test]
async fn short_retry_after_on_get_is_honored_once_then_succeeds() {
    let calls = Arc::new(AtomicUsize::new(0));
    let c2 = Arc::clone(&calls);
    let _mock = start(move |_r: &Req| {
        if c2.fetch_add(1, Ordering::SeqCst) == 0 {
            (
                429,
                r#"{"message":"secondary rate limit","_retry_after":0}"#.into(),
            )
        } else {
            ok(r#"{"default_branch":"main"}"#)
        }
    })
    .await;
    assert_eq!(default_branch(&cfg()).await.unwrap(), "main");
    assert_eq!(calls.load(Ordering::SeqCst), 2);
}

#[tokio::test]
async fn write_calls_are_never_retried_on_rate_limit_and_report_wait() {
    let mock = start(|r: &Req| match (r.method(), r.path()) {
        ("GET", "/repos/o/r") => ok(r#"{"default_branch":"main"}"#),
        ("GET", "/repos/o/r/git/ref/heads/feat") => ok(r#"{"object":{"sha":"a"}}"#),
        ("GET", "/repos/o/r/contents/src/a.rs") => not_found(),
        ("PUT", _) => (
            429,
            r#"{"message":"You have exceeded a secondary rate limit","_retry_after":30}"#.into(),
        ),
        ("POST", "/repos/o/r/pulls") => (
            403,
            r#"{"message":"API rate limit exceeded","_retry_after":60}"#.into(),
        ),
        _ => (500, "{}".into()),
    })
    .await;
    let err = put_file(&cfg(), "src/a.rs", "feat", "m", b"x")
        .await
        .unwrap_err();
    assert!(err.contains("hız sınırı") && err.contains("30 sn"), "{err}");
    assert_eq!(mock.count("PUT"), 1, "yazma isteği yeniden denendi");

    let err = create_pr(&cfg(), "feat", "t", "b").await.unwrap_err();
    assert!(err.contains("hız sınırı") && err.contains("60 sn"), "{err}");
    assert_eq!(mock.count("POST"), 1, "PR isteği yeniden denendi");
}

#[tokio::test]
async fn unauthorized_401_says_token_invalid() {
    let _mock = start(|_r: &Req| (401, r#"{"message":"Bad credentials"}"#.into())).await;
    let err = default_branch(&cfg()).await.unwrap_err();
    assert!(err.contains("Token geçersiz"), "{err}");
    assert!(!err.contains(TOKEN), "{err}");
}
