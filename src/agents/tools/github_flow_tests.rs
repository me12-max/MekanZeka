// ============================================================
// src/agents/tools/github_flow_tests.rs
//
// Araç düzeyi uçtan uca: assess_call → onay → invoke → (sahte) ağ.
// `agents → github` yönü mimari kurala uygundur; sahte sunucu
// `github::mock_tests` içinde paylaşılır.
// ============================================================

use crate::agents::tools::{GithubPrTool, GithubPushTool};
use crate::github::mock_tests::{TOKEN, repo_router, start};
use crate::github::util;
use crate::github::{clear_config, set_config};
use crate::types::agent_tool::{AgentTool, CallVerdict};
use std::path::PathBuf;

fn run<F: std::future::Future>(f: F) -> F::Output {
    tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .unwrap()
        .block_on(f)
}

fn v(items: &[&str]) -> Vec<String> {
    items.iter().map(|s| s.to_string()).collect()
}

fn ws(tag: &str) -> PathBuf {
    let d = std::env::temp_dir().join(format!("aether_ghflow_{tag}_{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&d);
    std::fs::create_dir_all(&d).unwrap();
    d
}

fn lock() -> std::sync::MutexGuard<'static, ()> {
    crate::github::TEST_LOCK
        .lock()
        .unwrap_or_else(|e| e.into_inner())
}

#[test]
fn approved_push_sends_exact_file_bytes_and_approval_is_one_shot() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let dir = ws("ok");
    std::fs::write(dir.join("a.rs"), "fn main() {}\n").unwrap();
    let tool = GithubPushTool::new(&dir);
    let args = v(&["a.rs", "src/a.rs", "feat", "fix: derle"]);

    run(async {
        let mock = start(repo_router(true, None)).await;
        assert!(matches!(
            tool.assess_call(&args),
            Some(CallVerdict::Ask { .. })
        ));
        let out = tool.invoke(args.clone()).await.expect("push başarılı");
        assert!(out.contains("OLUŞTURULDU"), "{out}");

        let put = mock.find("PUT", "/repos/o/r/contents/src/a.rs").unwrap();
        assert_eq!(
            put.json()["content"],
            util::base64_encode(b"fn main() {}\n")
        );
        assert_eq!(put.json()["message"], "fix: derle");
        assert_eq!(put.json()["branch"], "feat");

        // Aynı onay İKİNCİ kez kullanılamaz (tekrar oynatma yok).
        let before = mock.requests().len();
        let err = tool.invoke(args.clone()).await.unwrap_err();
        assert!(err.contains("onay kaydı yok"), "{err}");
        assert_eq!(mock.requests().len(), before, "ikinci çağrı ağa çıktı");
    });
    clear_config();
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn push_without_prior_approval_never_touches_the_network() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let dir = ws("noapproval");
    std::fs::write(dir.join("b.rs"), "// b\n").unwrap();
    let tool = GithubPushTool::new(&dir);
    run(async {
        let mock = start(repo_router(true, None)).await;
        let err = tool
            .invoke(v(&["b.rs", "src/b.rs", "feat", "m"]))
            .await
            .unwrap_err();
        assert!(err.contains("onay kaydı yok"), "{err}");
        assert!(mock.requests().is_empty(), "onaysız çağrı ağa çıktı");
    });
    clear_config();
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn file_changed_or_poisoned_after_approval_is_refused_without_network() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let dir = ws("tamper");
    let tool = GithubPushTool::new(&dir);

    run(async {
        let mock = start(repo_router(true, None)).await;

        // 1) Onaydan sonra içerik değişti.
        std::fs::write(dir.join("c.rs"), "// iyi\n").unwrap();
        let a1 = v(&["c.rs", "src/c.rs", "feat", "m"]);
        assert!(matches!(
            tool.assess_call(&a1),
            Some(CallVerdict::Ask { .. })
        ));
        std::fs::write(dir.join("c.rs"), "// kötü\n").unwrap();
        let err = tool.invoke(a1).await.unwrap_err();
        assert!(err.contains("değişti"), "{err}");

        // 2) Onaydan sonra dosyaya token sızdırıldı: invoke'ta yeniden taranır.
        std::fs::write(dir.join("d.rs"), "// temiz\n").unwrap();
        let a2 = v(&["d.rs", "src/d.rs", "feat", "m"]);
        assert!(matches!(
            tool.assess_call(&a2),
            Some(CallVerdict::Ask { .. })
        ));
        std::fs::write(dir.join("d.rs"), format!("k=\"{TOKEN}\"\n")).unwrap();
        let err = tool.invoke(a2).await.unwrap_err();
        assert!(!err.contains(TOKEN), "token hata metnine girdi: {err}");

        assert!(mock.requests().is_empty(), "reddedilen çağrı ağa çıktı");
    });
    clear_config();
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn commit_message_leaking_bound_token_is_denied_and_refused() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let dir = ws("msg");
    std::fs::write(dir.join("m.rs"), "// m\n").unwrap();
    let tool = GithubPushTool::new(&dir);
    let msg = format!("fix {TOKEN}");
    let args = v(&["m.rs", "src/m.rs", "feat", msg.as_str()]);
    assert!(matches!(
        tool.assess_call(&args),
        Some(CallVerdict::Deny { .. })
    ));
    run(async {
        let mock = start(repo_router(true, None)).await;
        let err = tool.invoke(args).await.unwrap_err();
        assert!(!err.contains(TOKEN), "{err}");
        assert!(mock.requests().is_empty());
    });
    clear_config();
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn push_to_branch_removed_from_allow_list_after_approval_is_refused() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let dir = ws("allow");
    std::fs::write(dir.join("e.rs"), "// e\n").unwrap();
    let tool = GithubPushTool::new(&dir);
    let args = v(&["e.rs", "src/e.rs", "feat", "m"]);
    run(async {
        let mock = start(repo_router(true, None)).await;
        assert!(matches!(
            tool.assess_call(&args),
            Some(CallVerdict::Ask { .. })
        ));
        // Kullanıcı ayarı onay ile çağrı arasında değiştirdi.
        set_config("o/r", TOKEN, &["baska".into()]).unwrap();
        let err = tool.invoke(args).await.unwrap_err();
        assert!(err.contains("izinli dallar"), "{err}");
        assert!(mock.requests().is_empty());
    });
    clear_config();
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn workspace_escape_and_ci_paths_are_denied_before_approval() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let dir = ws("deny");
    std::fs::write(dir.join("f.rs"), "// f\n").unwrap();
    let tool = GithubPushTool::new(&dir);
    for bad in [
        v(&["../etc/passwd", "a.txt", "feat", "m"]),
        v(&["f.rs", ".github/workflows/ci.yml", "feat", "m"]),
        v(&["f.rs", "src/f.rs", "main", "m"]),
        v(&["f.rs", "src/.env", "feat", "m"]),
    ] {
        assert!(
            matches!(tool.assess_call(&bad), Some(CallVerdict::Deny { .. })),
            "{bad:?}"
        );
    }
    clear_config();
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn pr_tool_opens_pr_only_from_allowed_branch_and_never_merges() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let tool = GithubPrTool;
    let ok = v(&["Fix: derleme", "feat", "açıklama"]);
    run(async {
        let mock = start(repo_router(true, None)).await;
        assert!(matches!(
            tool.assess_call(&ok),
            Some(CallVerdict::Ask { .. })
        ));
        let out = tool.invoke(ok.clone()).await.expect("PR açılmalı");
        assert!(out.contains("PR #7"), "{out}");
        let pr = mock.find("POST", "/repos/o/r/pulls").unwrap();
        assert_eq!(pr.json()["base"], "main");
        assert_eq!(pr.json()["head"], "feat");
        assert!(mock.requests().iter().all(|r| !r.path().contains("merge")));

        // İzinli olmayan dal: ağa çıkmadan ret.
        let before = mock.requests().len();
        let err = tool.invoke(v(&["t", "baska", ""])).await.unwrap_err();
        assert!(err.contains("izinli dallar"), "{err}");
        // Sır içeren başlık: ağa çıkmadan ret.
        let title = format!("t {TOKEN}");
        let err = tool
            .invoke(v(&[title.as_str(), "feat", ""]))
            .await
            .unwrap_err();
        assert!(!err.contains(TOKEN), "{err}");
        // Açıklamada sızan token da aynı şekilde.
        let err = tool
            .invoke(v(&["t", "feat", title.as_str()]))
            .await
            .unwrap_err();
        assert!(!err.contains(TOKEN), "{err}");
        assert_eq!(mock.requests().len(), before, "reddedilen PR ağa çıktı");
    });
    clear_config();
}

// ── gh_files_push: çok dosya, TEK commit ─────────────────────────────

use crate::agents::tools::GithubFilesPushTool;
use crate::github::mock_tests::git_data_router;

#[test]
fn approved_multi_file_push_makes_exactly_one_commit_from_approved_bytes() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let dir = ws("multi_ok");
    std::fs::write(dir.join("a.rs"), "fn a() {}\n").unwrap();
    std::fs::write(dir.join("b.md"), "# b\n").unwrap();
    let tool = GithubFilesPushTool::new(&dir);
    let args = v(&["iki dosya", "feat", "a.rs", "src/a.rs", "b.md", "docs/b.md"]);
    run(async {
        let mock = start(git_data_router(200)).await;
        match tool.assess_call(&args) {
            Some(CallVerdict::Ask { reason }) => {
                assert!(
                    reason.contains("2 dosya") && reason.contains("src/a.rs"),
                    "{reason}"
                );
                assert!(reason.contains("docs/b.md"), "{reason}");
            }
            other => panic!("Ask bekleniyordu: {other:?}"),
        }
        let out = tool.invoke(args.clone()).await.expect("commit");
        assert!(out.contains("2 dosya TEK commit"), "{out}");
        let reqs = mock.requests();
        let n = |p: &str| {
            reqs.iter()
                .filter(|r| r.method() == "POST" && r.path() == p)
                .count()
        };
        assert_eq!(n("/repos/o/r/git/commits"), 1);
        assert_eq!(n("/repos/o/r/git/blobs"), 2);
        let blob = reqs.iter().find(|r| r.path().ends_with("/blobs")).unwrap();
        assert_eq!(blob.json()["content"], util::base64_encode(b"fn a() {}\n"));

        // Tek kullanımlık onay.
        let before = mock.requests().len();
        let err = tool.invoke(args).await.unwrap_err();
        assert!(err.contains("onay kaydı yok"), "{err}");
        assert_eq!(mock.requests().len(), before);
    });
    clear_config();
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn multi_file_tamper_one_file_after_approval_is_refused_without_network() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let dir = ws("multi_tamper");
    std::fs::write(dir.join("a.rs"), "// a\n").unwrap();
    std::fs::write(dir.join("b.rs"), "// b\n").unwrap();
    let tool = GithubFilesPushTool::new(&dir);
    let args = v(&["m", "feat", "a.rs", "src/a.rs", "b.rs", "src/b.rs"]);
    run(async {
        let mock = start(git_data_router(200)).await;
        // Onaysız doğrudan invoke → ağ yok.
        let err = tool.invoke(args.clone()).await.unwrap_err();
        assert!(err.contains("onay kaydı yok"), "{err}");

        assert!(matches!(
            tool.assess_call(&args),
            Some(CallVerdict::Ask { .. })
        ));
        std::fs::write(dir.join("b.rs"), "// b KOTU\n").unwrap();
        let err = tool.invoke(args.clone()).await.unwrap_err();
        assert!(err.contains("değişti"), "{err}");

        // Onaydan sonra ikinci dosyaya sır konursa: reddedilir, token sızmaz.
        std::fs::write(dir.join("b.rs"), "// b\n").unwrap();
        assert!(matches!(
            tool.assess_call(&args),
            Some(CallVerdict::Ask { .. })
        ));
        std::fs::write(dir.join("b.rs"), format!("k=\"{TOKEN}\"\n")).unwrap();
        let err = tool.invoke(args).await.unwrap_err();
        assert!(!err.contains(TOKEN), "{err}");
        assert!(mock.requests().is_empty(), "reddedilen çağrı ağa çıktı");
    });
    clear_config();
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn multi_file_secret_in_any_file_or_unlisted_branch_is_denied_before_approval() {
    let _g = lock();
    set_config("o/r", TOKEN, &["feat".into()]).unwrap();
    let dir = ws("multi_deny");
    std::fs::write(dir.join("ok.rs"), "// ok\n").unwrap();
    std::fs::write(dir.join("bad.rs"), format!("k=\"ghp_{}\"", "z".repeat(36))).unwrap();
    std::fs::write(dir.join("bin.dat"), [1u8, 0, 2]).unwrap();
    let tool = GithubFilesPushTool::new(&dir);
    for bad in [
        v(&["m", "feat", "ok.rs", "src/ok.rs", "bad.rs", "src/bad.rs"]),
        v(&["m", "feat", "ok.rs", "src/ok.rs", "bin.dat", "src/bin.dat"]),
        v(&["m", "feat", "ok.rs", "src/ok.rs", "yok.rs", "src/yok.rs"]),
        v(&["m", "baska", "ok.rs", "src/ok.rs"]),
    ] {
        assert!(
            matches!(tool.assess_call(&bad), Some(CallVerdict::Deny { .. })),
            "{bad:?}"
        );
    }
    clear_config();
    let _ = std::fs::remove_dir_all(&dir);
}
