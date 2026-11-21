// ============================================================
// src/tests/workspace_tool_tests.rs
//
// Workspace araçları: argüman sözleşmesi, ön-denetim (assess_call),
// capability + governor zinciri ve gerçek dosya işlemleri.
// ============================================================

use std::sync::Arc;

use uuid::Uuid;

use crate::agents::capabilities::AgentCapability;
use crate::agents::workspace_tool::{WorkspaceAgentTool, WorkspaceToolKind};
use crate::security::capability_engine::CapabilityEngine;
use crate::security::governor::{GovernorDecision, SecurityGovernor};
use crate::security::risk_engine::RiskEngine;
use crate::types::agent_tool::{AgentTool, CallVerdict};

fn a(items: &[&str]) -> Vec<String> {
    items.iter().map(|s| s.to_string()).collect()
}

fn ws() -> (tempfile::TempDir, Arc<mekanzeka_workspace::Workspace>) {
    let dir = tempfile::tempdir().unwrap();
    let w = Arc::new(mekanzeka_workspace::Workspace::open(dir.path()).unwrap());
    (dir, w)
}

fn tool(w: &Arc<mekanzeka_workspace::Workspace>, k: WorkspaceToolKind) -> Arc<dyn AgentTool> {
    Arc::new(WorkspaceAgentTool::new(w.clone(), k))
}

// ── katalog ──

#[test]
fn all_kinds_have_unique_names_and_argument_contracts() {
    let (_d, w) = ws();
    let mut names = std::collections::HashSet::new();
    for k in WorkspaceToolKind::ALL {
        let t = WorkspaceAgentTool::new(w.clone(), k);
        assert!(names.insert(t.name()), "yinelenen ad: {}", t.name());
        assert!(t.name().starts_with("workspace_"));
        assert!(
            t.description().contains("Argüman"),
            "{} açıklaması argüman sözleşmesini anlatmalı",
            t.name()
        );
    }
    assert_eq!(names.len(), WorkspaceToolKind::ALL.len());
    assert_eq!(names.len(), 23);
}

#[test]
fn capabilities_and_risk_follow_the_blast_radius() {
    use crate::types::agent_tool::RiskLevel as R;
    let (_d, w) = ws();
    let cap_risk = |k| {
        let t = WorkspaceAgentTool::new(w.clone(), k);
        (t.required_capability(), t.risk_level())
    };
    assert_eq!(
        cap_risk(WorkspaceToolKind::Read),
        (Some(AgentCapability::WorkspaceRead), R::Low)
    );
    assert_eq!(
        cap_risk(WorkspaceToolKind::GitStatus),
        (Some(AgentCapability::WorkspaceRead), R::Low)
    );
    assert_eq!(
        cap_risk(WorkspaceToolKind::Write),
        (Some(AgentCapability::WorkspaceWrite), R::Medium)
    );
    assert_eq!(
        cap_risk(WorkspaceToolKind::Patch),
        (Some(AgentCapability::WorkspaceWrite), R::Medium)
    );
    assert_eq!(
        cap_risk(WorkspaceToolKind::Rename),
        (Some(AgentCapability::WorkspaceMutate), R::High)
    );
    assert_eq!(
        cap_risk(WorkspaceToolKind::Delete),
        (Some(AgentCapability::WorkspaceMutate), R::High)
    );
}

#[test]
fn git_write_tools_need_write_capability_and_commit_always_asks() {
    use crate::types::agent_tool::RiskLevel as R;
    let (_d, w) = ws();
    for k in [
        WorkspaceToolKind::GitStage,
        WorkspaceToolKind::GitUnstage,
        WorkspaceToolKind::GitCommit,
    ] {
        let t = WorkspaceAgentTool::new(w.clone(), k);
        assert_eq!(
            t.required_capability(),
            Some(AgentCapability::WorkspaceWrite)
        );
        assert_eq!(t.risk_level(), R::Medium);
    }
    // Stage/unstage temiz yolda onaysız; commit mesajı yol sanılıp reddedilmez.
    let stage = WorkspaceAgentTool::new(w.clone(), WorkspaceToolKind::GitStage);
    assert_eq!(stage.assess_call(&a(&["src/a.rs"])), None);
    assert!(matches!(
        stage.assess_call(&a(&["../x"])),
        Some(CallVerdict::Deny { .. })
    ));
    assert!(matches!(
        stage.assess_call(&a(&[".git/config"])),
        Some(CallVerdict::Deny { .. })
    ));
    let commit = WorkspaceAgentTool::new(w, WorkspaceToolKind::GitCommit);
    assert!(matches!(
        commit.assess_call(&a(&["fix: a/../b düzeltildi"])),
        Some(CallVerdict::Ask { .. })
    ));
}

#[tokio::test]
async fn git_commit_rejects_an_empty_message_before_touching_git() {
    let (_d, w) = ws();
    let commit = WorkspaceAgentTool::new(w, WorkspaceToolKind::GitCommit);
    let err = commit.invoke(a(&["   "])).await.unwrap_err();
    assert!(err.contains("boş"), "{err}");
    assert!(commit.invoke(vec![]).await.is_err());
}

#[tokio::test]
async fn git_stage_then_commit_round_trip_through_the_tools() {
    if !mekanzeka_workspace::cli_available() {
        return; // git yoksa (ör. asgari ortam) atla
    }
    let (d, w) = ws();
    mekanzeka_workspace::default_backend()
        .init(d.path())
        .unwrap();
    std::fs::write(d.path().join("a.txt"), "merhaba\n").unwrap();

    let stage = WorkspaceAgentTool::new(w.clone(), WorkspaceToolKind::GitStage);
    stage.invoke(a(&["a.txt"])).await.expect("stage");
    let commit = WorkspaceAgentTool::new(w.clone(), WorkspaceToolKind::GitCommit);
    commit.invoke(a(&["ilk commit"])).await.expect("commit");

    let log = WorkspaceAgentTool::new(w, WorkspaceToolKind::GitLog);
    let out = log.invoke(a(&["5"])).await.expect("log");
    assert!(out.contains("ilk commit"), "{out}");
}

// ── assess_call ──

#[test]
fn assess_denies_traversal_absolute_and_nul_paths() {
    let (_d, w) = ws();
    let t = WorkspaceAgentTool::new(w, WorkspaceToolKind::Read);
    for bad in [
        "../x",
        "a/../../x",
        "..",
        "/etc/passwd",
        "\\win",
        "C:\\x",
        "a\0b",
    ] {
        assert!(
            matches!(t.assess_call(&a(&[bad])), Some(CallVerdict::Deny { .. })),
            "{bad:?} reddedilmeliydi"
        );
    }
    assert_eq!(t.assess_call(&a(&["notlar/a.txt"])), None);
    assert_eq!(t.assess_call(&a(&["."])), None);
    assert_eq!(
        t.assess_call(&a(&["a..b/c"])),
        None,
        "'..' içeren ama bileşen olmayan ad serbest"
    );
}

#[test]
fn assess_checks_both_paths_of_rename_but_not_the_search_query() {
    let (_d, w) = ws();
    let r = WorkspaceAgentTool::new(w.clone(), WorkspaceToolKind::Rename);
    assert!(matches!(
        r.assess_call(&a(&["ok.txt", "../out.txt"])),
        Some(CallVerdict::Deny { .. })
    ));
    let s = WorkspaceAgentTool::new(w, WorkspaceToolKind::Search);
    assert_eq!(s.assess_call(&a(&["../x /etc"])), None);
}

#[test]
fn assess_git_dir_read_asks_but_mutation_is_denied() {
    let (_d, w) = ws();
    let read = WorkspaceAgentTool::new(w.clone(), WorkspaceToolKind::Read);
    assert!(matches!(
        read.assess_call(&a(&[".git/config"])),
        Some(CallVerdict::Ask { .. })
    ));
    assert!(matches!(
        read.assess_call(&a(&["sub/.GIT/config"])),
        Some(CallVerdict::Ask { .. })
    ));
    let write = WorkspaceAgentTool::new(w.clone(), WorkspaceToolKind::Write);
    assert!(matches!(
        write.assess_call(&a(&[".git/hooks/x", "boom"])),
        Some(CallVerdict::Deny { .. })
    ));
    let del = WorkspaceAgentTool::new(w, WorkspaceToolKind::Delete);
    assert!(matches!(
        del.assess_call(&a(&[".git"])),
        Some(CallVerdict::Deny { .. })
    ));
}

// ── gerçek işlemler ──

#[tokio::test]
async fn write_read_patch_roundtrip() {
    let (dir, w) = ws();
    tool(&w, WorkspaceToolKind::Write)
        .invoke(a(&["notlar.txt", "merhaba dünya"]))
        .await
        .unwrap();
    assert_eq!(
        std::fs::read_to_string(dir.path().join("notlar.txt")).unwrap(),
        "merhaba dünya"
    );

    let out = tool(&w, WorkspaceToolKind::Read)
        .invoke(a(&["notlar.txt"]))
        .await
        .unwrap();
    assert!(out.contains("merhaba dünya"), "{out}");

    let edits = r#"[{"find":"dünya","replace":"agent","expected_matches":1}]"#;
    tool(&w, WorkspaceToolKind::Patch)
        .invoke(a(&["notlar.txt", edits]))
        .await
        .unwrap();
    assert_eq!(
        std::fs::read_to_string(dir.path().join("notlar.txt")).unwrap(),
        "merhaba agent"
    );
}

#[tokio::test]
async fn list_root_with_dot_works() {
    let (_d, w) = ws();
    tool(&w, WorkspaceToolKind::CreateFile)
        .invoke(a(&["x.txt"]))
        .await
        .unwrap();
    let out = tool(&w, WorkspaceToolKind::List)
        .invoke(a(&["."]))
        .await
        .unwrap();
    let v: serde_json::Value = serde_json::from_str(&out).expect("çıktı geçerli JSON olmalı");
    assert_eq!(v["kind"], "entries");
    assert_eq!(v["entries"][0]["name"], "x.txt");
}

#[tokio::test]
async fn search_returns_matches_as_json() {
    let (_d, w) = ws();
    tool(&w, WorkspaceToolKind::Write)
        .invoke(a(&["a.txt", "bulunacak kelime burada"]))
        .await
        .unwrap();
    let out = tool(&w, WorkspaceToolKind::Search)
        .invoke(a(&["kelime"]))
        .await
        .unwrap();
    let v: serde_json::Value = serde_json::from_str(&out).expect("çıktı geçerli JSON olmalı");
    assert_eq!(v["kind"], "search");
    assert_eq!(v["matches"][0]["path"], "a.txt");
}

#[tokio::test]
async fn missing_and_invalid_arguments_are_clean_errors() {
    let (_d, w) = ws();
    assert!(
        tool(&w, WorkspaceToolKind::Read)
            .invoke(vec![])
            .await
            .is_err()
    );
    assert!(
        tool(&w, WorkspaceToolKind::Write)
            .invoke(a(&["f.txt"]))
            .await
            .is_err()
    );
    assert!(
        tool(&w, WorkspaceToolKind::Patch)
            .invoke(a(&["f.txt", "json-degil"]))
            .await
            .is_err()
    );
    assert!(
        tool(&w, WorkspaceToolKind::Read)
            .invoke(a(&["yok.txt"]))
            .await
            .is_err()
    );
}

#[tokio::test]
async fn read_has_a_hard_file_cap_but_big_files_are_windowed() {
    let (dir, w) = ws();
    // 1 MiB'ı aşan dosya bellek koruması için hâlâ okunmaz.
    std::fs::write(dir.path().join("huge.txt"), "x".repeat(2 * 1024 * 1024)).unwrap();
    assert!(
        tool(&w, WorkspaceToolKind::Read)
            .invoke(a(&["huge.txt"]))
            .await
            .is_err()
    );

    // 200 KiB'lık dosya (eskiden hata) artık pencereli okunur ve devam edilebilir.
    let lines: String = (1..=4000)
        .map(|i| format!("satir {i:05} ................................\n"))
        .collect();
    std::fs::write(dir.path().join("big.txt"), &lines).unwrap();
    let t = tool(&w, WorkspaceToolKind::Read);
    let first: serde_json::Value =
        serde_json::from_str(&t.invoke(a(&["big.txt", "999999999"])).await.unwrap()).unwrap();
    assert_eq!(first["kind"], "file");
    assert_eq!(first["window"]["start_line"], 1);
    assert_eq!(first["window"]["truncated"], true);
    assert_eq!(first["window"]["total_lines"], 4000);
    assert!(first["content"].as_str().unwrap().chars().count() <= 10_000);
    let next = first["window"]["next_start_line"].as_u64().unwrap();
    assert!(next > 1);

    // Kaldığı yerden devam: ilk satır tam olarak next_start_line.
    let second: serde_json::Value = serde_json::from_str(
        &t.invoke(a(&["big.txt", "8000", &next.to_string()]))
            .await
            .unwrap(),
    )
    .unwrap();
    assert!(
        second["content"]
            .as_str()
            .unwrap()
            .starts_with(&format!("satir {next:05}"))
    );
    // Dosya sonundan sonraki satır → temiz hata.
    assert!(t.invoke(a(&["big.txt", "100", "99999"])).await.is_err());
}

#[tokio::test]
async fn small_file_read_reports_a_complete_window() {
    let (_d, w) = ws();
    tool(&w, WorkspaceToolKind::Write)
        .invoke(a(&["k.txt", "bir\niki\n"]))
        .await
        .unwrap();
    let v: serde_json::Value = serde_json::from_str(
        &tool(&w, WorkspaceToolKind::Read)
            .invoke(a(&["k.txt"]))
            .await
            .unwrap(),
    )
    .unwrap();
    assert_eq!(v["content"], "bir\niki\n");
    assert_eq!(v["window"]["truncated"], false);
    assert!(v["window"]["next_start_line"].is_null());
}

#[tokio::test]
async fn invoke_cannot_escape_even_if_precheck_is_bypassed() {
    // assess_call atlansa bile crate path guard dışarı çıkarmaz.
    let (_d, w) = ws();
    assert!(
        tool(&w, WorkspaceToolKind::Read)
            .invoke(a(&["../x"]))
            .await
            .is_err()
    );
    assert!(
        tool(&w, WorkspaceToolKind::Write)
            .invoke(a(&["../x", "z"]))
            .await
            .is_err()
    );
    assert!(
        tool(&w, WorkspaceToolKind::Delete)
            .invoke(a(&["."]))
            .await
            .is_err()
    );
}

// ── governor zinciri ──

fn governor(agent: Uuid, caps: &[AgentCapability]) -> SecurityGovernor {
    let ce = Arc::new(CapabilityEngine::new());
    for c in caps {
        ce.grant_capability(agent, *c);
    }
    SecurityGovernor::new(Some(ce), Some(Arc::new(RiskEngine::new())))
}

#[test]
fn governor_read_allowed_with_workspace_read() {
    let (_d, w) = ws();
    let agent = Uuid::new_v4();
    let g = governor(agent, &[AgentCapability::WorkspaceRead]);
    let t = tool(&w, WorkspaceToolKind::Read);
    assert_eq!(
        g.evaluate_call(agent, &t, &a(&["a.txt"])),
        GovernorDecision::Allow
    );
}

#[test]
fn governor_denies_write_without_workspace_write() {
    let (_d, w) = ws();
    let agent = Uuid::new_v4();
    let g = governor(agent, &[AgentCapability::WorkspaceRead]);
    let t = tool(&w, WorkspaceToolKind::Write);
    assert!(matches!(
        g.evaluate_call(agent, &t, &a(&["a.txt", "x"])),
        GovernorDecision::Deny { .. }
    ));
}

#[test]
fn governor_delete_needs_approval_even_with_mutate_and_traversal_is_denied() {
    let (_d, w) = ws();
    let agent = Uuid::new_v4();
    let g = governor(agent, &[AgentCapability::WorkspaceMutate]);
    let t = tool(&w, WorkspaceToolKind::Delete);
    assert!(matches!(
        g.evaluate_call(agent, &t, &a(&["a.txt"])),
        GovernorDecision::RequiresApproval { .. }
    ));
    assert!(matches!(
        g.evaluate_call(agent, &t, &a(&["../a.txt"])),
        GovernorDecision::Deny { .. }
    ));
}

#[test]
fn governor_git_read_asks_for_approval() {
    let (_d, w) = ws();
    let agent = Uuid::new_v4();
    let g = governor(agent, &[AgentCapability::WorkspaceRead]);
    let t = tool(&w, WorkspaceToolKind::Read);
    assert!(matches!(
        g.evaluate_call(agent, &t, &a(&[".git/config"])),
        GovernorDecision::RequiresApproval { .. }
    ));
}

#[test]
fn capability_grants_are_independent() {
    let agent = Uuid::new_v4();
    let ce = CapabilityEngine::new();
    ce.grant_capability(agent, AgentCapability::WorkspaceWrite);
    assert!(
        ce.check(&agent, Some(AgentCapability::WorkspaceWrite))
            .is_allowed()
    );
    assert!(
        !ce.check(&agent, Some(AgentCapability::WorkspaceRead))
            .is_allowed()
    );
    assert!(
        !ce.check(&agent, Some(AgentCapability::WorkspaceMutate))
            .is_allowed()
    );
    assert!(
        !ce.check(&agent, Some(AgentCapability::TerminalExecution))
            .is_allowed()
    );
}

// ── Değişiklik günlüğü (Faz 3e) ──
//
// Günlük süreç genelinde ortaktır ve testler paralel koşar; bu yüzden her test
// benzersiz bir dosya adıyla yalnızca KENDİ kayıtlarına bakar.

use crate::agents::tools::change_journal::{self, ChangeKind};

#[tokio::test]
async fn journal_records_create_modify_and_delete_with_before_after() {
    let (_d, w) = ws();
    let write = tool(&w, WorkspaceToolKind::Write);
    let del = tool(&w, WorkspaceToolKind::Delete);
    let name = "journal_cmd_unique.txt";

    write.invoke(a(&[name, "bir\n"])).await.unwrap();
    write.invoke(a(&[name, "iki\n"])).await.unwrap();
    del.invoke(a(&[name])).await.unwrap();

    let recs = change_journal::global().list(Some(name), 10); // yeniden eskiye
    assert_eq!(recs.len(), 3, "{recs:?}");

    let (deleted, modified, created) = (&recs[0], &recs[1], &recs[2]);
    assert_eq!(created.kind, ChangeKind::Created);
    assert_eq!(created.before, None);
    assert_eq!(created.after.as_deref(), Some("bir\n"));

    assert_eq!(modified.kind, ChangeKind::Modified);
    assert_eq!(modified.before.as_deref(), Some("bir\n"));
    assert_eq!(modified.after.as_deref(), Some("iki\n"));

    assert_eq!(deleted.kind, ChangeKind::Deleted);
    assert_eq!(deleted.before.as_deref(), Some("iki\n"));
    assert!(deleted.is_revertible());
}

#[tokio::test]
async fn journal_records_patch_and_rename_but_not_failures() {
    let (_d, w) = ws();
    let write = tool(&w, WorkspaceToolKind::Write);
    let rename = tool(&w, WorkspaceToolKind::Rename);
    let patch = tool(&w, WorkspaceToolKind::Patch);

    write
        .invoke(a(&["journal_rn_from.txt", "merhaba dünya"]))
        .await
        .unwrap();
    rename
        .invoke(a(&["journal_rn_from.txt", "journal_rn_to.txt"]))
        .await
        .unwrap();
    let recs = change_journal::global().list(Some("journal_rn_to.txt"), 5);
    assert_eq!(recs.len(), 1);
    assert_eq!(
        recs[0].kind,
        ChangeKind::Renamed {
            from: "journal_rn_from.txt".into()
        }
    );

    // Var olmayan dosyaya yama: hata, günlüğe kayıt YOK.
    let before = change_journal::global()
        .list(Some("journal_missing.txt"), 5)
        .len();
    let r = patch
        .invoke(a(&[
            "journal_missing.txt",
            r#"[{"find":"a","replace":"b"}]"#,
        ]))
        .await;
    assert!(r.is_err());
    assert_eq!(
        change_journal::global()
            .list(Some("journal_missing.txt"), 5)
            .len(),
        before
    );
}

#[tokio::test]
async fn journal_marks_oversized_edits_as_clipped_and_unrevertible() {
    let (_d, w) = ws();
    let write = tool(&w, WorkspaceToolKind::Write);
    let big = "x".repeat(change_journal::MAX_CONTENT_BYTES + 10);
    write
        .invoke(a(&["journal_big_unique.txt", big.as_str()]))
        .await
        .unwrap();
    let recs = change_journal::global().list(Some("journal_big_unique.txt"), 5);
    assert_eq!(recs.len(), 1);
    assert!(recs[0].clipped);
    assert!(!recs[0].is_revertible());
}
