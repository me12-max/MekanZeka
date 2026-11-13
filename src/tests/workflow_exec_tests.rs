// ============================================================
// src/tests/workflow_exec_tests.rs
//
// Workflow YÜRÜTME testleri: düğümler task sonucunu gerçekten bekler mi,
// bağımlılık sırası, paralellik, hata yayılımı, modül hash doğrulaması.
//
// Gerçek worker/WASM yerine küçük bir "sahte runtime" tüketicisi kullanılır:
// kuyruğa gelen her task'ı persistence'a yazar, kısa süre bekler ve
// Completed/Failed olarak işaretleyip olay yayınlar.
// ============================================================

use std::collections::HashMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use tokio::sync::mpsc;

use crate::ai::routing::router::ProviderRouter;
use crate::events::bus::{EventBus, SystemEvent};
use crate::events::task::TaskEvent;
use crate::persistence::engine::PersistenceEngine;
use crate::persistence::models::PersistedTask;
use crate::runtime::api::RuntimeHandle;
use crate::task::priority::TaskPriority;
use crate::task::task::{TaskDefinition, TaskState};
use crate::workflows::compiler::{StepDsl, WorkflowDsl};
use crate::workflows::engine::WorkflowEngine;

// ── Sahte runtime ─────────────────────────────────────────

#[derive(Clone, Copy)]
enum Behaviour {
    Complete,
    Fail(&'static str),
    Hang,
}

struct Harness {
    handle: RuntimeHandle,
    log: Arc<Mutex<Vec<String>>>,
    seen: Arc<Mutex<Vec<TaskDefinition>>>,
    _dir: tempfile::TempDir,
}

impl Harness {
    fn pos(&self, entry: &str) -> usize {
        let log = self.log.lock().unwrap();
        log.iter()
            .position(|e| e == entry)
            .unwrap_or_else(|| panic!("log'da '{entry}' yok: {:?}", *log))
    }

    fn has(&self, entry: &str) -> bool {
        self.log.lock().unwrap().iter().any(|e| e == entry)
    }
}

/// `behave(entrypoint)` her task'ın sonucunu belirler. `publish_events=false`
/// ise yalnızca persistence güncellenir (kaçırılan olay senaryosu).
fn harness(
    behave: impl Fn(&str) -> Behaviour + Send + Sync + 'static,
    delay_ms: u64,
    publish_events: bool,
) -> Harness {
    let dir = tempfile::tempdir().unwrap();
    let db = Arc::new(PersistenceEngine::open(dir.path().to_str().unwrap()).unwrap());
    let bus = EventBus::new(256);
    let (tx, mut rx) = mpsc::channel::<TaskDefinition>(64);
    let handle = RuntimeHandle::new(tx).with_observers(bus.clone(), db.clone());

    let log = Arc::new(Mutex::new(Vec::new()));
    let seen = Arc::new(Mutex::new(Vec::new()));
    let behave = Arc::new(behave);

    {
        let log = log.clone();
        let seen = seen.clone();
        tokio::spawn(async move {
            while let Some(task) = rx.recv().await {
                let (db, bus, log, seen, behave) = (
                    db.clone(),
                    bus.clone(),
                    log.clone(),
                    seen.clone(),
                    behave.clone(),
                );
                tokio::spawn(async move {
                    let id = task.id;
                    let entry = task.entrypoint.clone();
                    let now = chrono::Utc::now();
                    let _ = db.persist_task(&PersistedTask {
                        task: task.clone(),
                        created_at: now,
                        updated_at: now,
                        attempts: 0,
                        last_error: None,
                    });
                    seen.lock().unwrap().push(task);
                    log.lock().unwrap().push(format!("start:{entry}"));

                    tokio::time::sleep(Duration::from_millis(delay_ms)).await;

                    match (*behave)(&entry) {
                        Behaviour::Complete => {
                            log.lock().unwrap().push(format!("end:{entry}"));
                            let _ = db.update_task_state(&id, TaskState::Completed);
                            if publish_events {
                                bus.publish(SystemEvent::Task(TaskEvent::TaskCompleted {
                                    task_id: id,
                                }));
                            }
                        }
                        Behaviour::Fail(msg) => {
                            log.lock().unwrap().push(format!("end:{entry}"));
                            let _ = db.set_task_failed(&id, msg.to_string());
                            if publish_events {
                                bus.publish(SystemEvent::Task(TaskEvent::TaskFailed {
                                    task_id: id,
                                }));
                            }
                        }
                        Behaviour::Hang => {}
                    }
                });
            }
        });
    }

    Harness {
        handle,
        log,
        seen,
        _dir: dir,
    }
}

fn valid_hash() -> String {
    "ab".repeat(32)
}

fn step(id: &str, entry: &str, deps: Vec<&str>, retryable: bool) -> StepDsl {
    let mut labels = HashMap::new();
    labels.insert("module_hash".to_string(), valid_hash());
    StepDsl {
        id: id.to_string(),
        name: id.to_string(),
        kind: "wasm".to_string(),
        entrypoint: Some(entry.to_string()),
        depends_on: deps.into_iter().map(String::from).collect(),
        retryable,
        labels,
    }
}

fn dsl(steps: Vec<StepDsl>) -> WorkflowDsl {
    WorkflowDsl {
        name: "exec-test".to_string(),
        version: Some(1),
        steps,
    }
}

async fn run(h: &Harness, d: &WorkflowDsl) -> Result<(), String> {
    WorkflowEngine::run_dsl(d, h.handle.clone(), Arc::new(ProviderRouter::new()))
        .await
        .map(|_| ())
        .map_err(|e| e.to_string())
}

// ── submit_and_wait ───────────────────────────────────────

fn bare_task(entry: &str) -> TaskDefinition {
    // Çalıştırma için gerçek bir workflow düğümünden task üretmek yerine
    // minimal bir TaskDefinition: harness yalnızca entrypoint'e bakar.
    crate::tests::helpers::make_task(TaskPriority::Normal, entry)
}

#[tokio::test]
async fn submit_and_wait_returns_ok_when_task_completes() {
    let h = harness(|_| Behaviour::Complete, 20, true);
    h.handle
        .submit_and_wait(bare_task("ok"), Duration::from_secs(5))
        .await
        .expect("task tamamlanmalı");
    assert!(h.has("end:ok"));
}

#[tokio::test]
async fn submit_and_wait_surfaces_the_failure_reason() {
    let h = harness(|_| Behaviour::Fail("boom: modül yok"), 20, true);
    let err = h
        .handle
        .submit_and_wait(bare_task("bad"), Duration::from_secs(5))
        .await
        .expect_err("başarısız olmalı");
    assert!(err.to_string().contains("boom: modül yok"), "{err}");
}

#[tokio::test]
async fn submit_and_wait_times_out_when_task_never_finishes() {
    let h = harness(|_| Behaviour::Hang, 10, true);
    let err = h
        .handle
        .submit_and_wait(bare_task("hang"), Duration::from_millis(300))
        .await
        .expect_err("zaman aşımı olmalı");
    assert!(err.to_string().contains("zaman aşımı"), "{err}");
}

#[tokio::test]
async fn submit_and_wait_without_observers_is_an_error_not_a_silent_success() {
    let (tx, _rx) = mpsc::channel::<TaskDefinition>(4);
    let handle = RuntimeHandle::new(tx);
    assert!(!handle.can_wait());
    let err = handle
        .submit_and_wait(bare_task("x"), Duration::from_millis(100))
        .await
        .expect_err("izleyici yokken hata verilmeli");
    assert!(err.to_string().contains("izleyemiyor"), "{err}");
}

#[tokio::test]
async fn submit_and_wait_completes_via_persistence_when_event_is_missed() {
    // Olay hiç yayınlanmaz; yalnızca kalıcı durum Completed olur.
    let h = harness(|_| Behaviour::Complete, 20, false);
    h.handle
        .submit_and_wait(bare_task("quiet"), Duration::from_secs(5))
        .await
        .expect("persistence yoklaması sonucu yakalamalı");
}

// ── Workflow yürütme ──────────────────────────────────────

#[tokio::test]
async fn dependent_node_starts_only_after_its_dependency_finished() {
    let h = harness(|_| Behaviour::Complete, 120, true);
    let d = dsl(vec![
        step("a", "a", vec![], false),
        step("b", "b", vec!["a"], false),
    ]);
    run(&h, &d).await.expect("workflow tamamlanmalı");
    assert!(
        h.pos("end:a") < h.pos("start:b"),
        "b, a bitmeden başlamamalı: {:?}",
        h.log.lock().unwrap()
    );
}

#[tokio::test]
async fn failed_task_fails_the_workflow_and_blocks_dependents() {
    let h = harness(
        |e| {
            if e == "a" {
                Behaviour::Fail("trap: unreachable")
            } else {
                Behaviour::Complete
            }
        },
        20,
        true,
    );
    let d = dsl(vec![
        step("a", "a", vec![], false),
        step("b", "b", vec!["a"], false),
    ]);
    let err = run(&h, &d).await.expect_err("workflow başarısız olmalı");
    assert!(err.contains("trap: unreachable"), "{err}");
    assert!(!h.has("start:b"), "bağımlı düğüm hiç başlamamalı");
}

#[tokio::test]
async fn ready_nodes_of_the_same_level_run_in_parallel() {
    let h = harness(|_| Behaviour::Complete, 150, true);
    let d = dsl(vec![
        step("r", "r", vec![], false),
        step("a", "a", vec!["r"], false),
        step("b", "b", vec!["r"], false),
    ]);
    run(&h, &d).await.expect("workflow tamamlanmalı");
    assert!(
        h.pos("start:b") < h.pos("end:a") && h.pos("start:a") < h.pos("end:b"),
        "a ve b üst üste çalışmalı: {:?}",
        h.log.lock().unwrap()
    );
}

#[tokio::test]
async fn on_error_continue_lets_the_workflow_proceed() {
    let h = harness(
        |e| {
            if e == "a" {
                Behaviour::Fail("opsiyonel adım patladı")
            } else {
                Behaviour::Complete
            }
        },
        20,
        true,
    );
    let mut a = step("a", "a", vec![], false);
    a.labels
        .insert("on_error".to_string(), "continue".to_string());
    let d = dsl(vec![a, step("b", "b", vec!["a"], false)]);
    run(&h, &d).await.expect("on_error=continue hatayı yutmalı");
    assert!(h.has("end:b"), "bağımlı düğüm yine de çalışmalı");
}

#[tokio::test]
async fn wasm_node_without_module_hash_fails_before_submitting_anything() {
    let h = harness(|_| Behaviour::Complete, 10, true);
    let mut s = step("a", "a", vec![], false);
    s.labels.clear();
    let err = run(&h, &dsl(vec![s])).await.expect_err("hash zorunlu");
    assert!(err.contains("module_hash"), "{err}");
    assert!(h.log.lock().unwrap().is_empty(), "hiç task gönderilmemeli");
}

#[tokio::test]
async fn malformed_module_hash_is_rejected_with_a_clear_message() {
    let h = harness(|_| Behaviour::Complete, 10, true);
    let mut s = step("a", "a", vec![], false);
    s.labels
        .insert("module_hash".to_string(), "abc".to_string());
    let err = run(&h, &dsl(vec![s])).await.expect_err("geçersiz hash");
    assert!(err.contains("64 haneli"), "{err}");
}

#[tokio::test]
async fn task_gets_real_module_hash_entrypoint_and_retry_mapping() {
    let h = harness(|_| Behaviour::Complete, 10, true);

    run(&h, &dsl(vec![step("s1", "run", vec![], false)]))
        .await
        .unwrap();
    run(&h, &dsl(vec![step("s2", "run2", vec![], true)]))
        .await
        .unwrap();

    let seen = h.seen.lock().unwrap();
    let first = seen.iter().find(|t| t.entrypoint == "run").unwrap();
    let second = seen.iter().find(|t| t.entrypoint == "run2").unwrap();

    assert_eq!(first.wasm_module_hash, [0xab; 32], "gerçek hash taşınmalı");
    assert!(first.has_module());
    assert_eq!(
        first.retry_policy.max_attempts, 0,
        "retryable=false → deneme yok"
    );
    assert_eq!(
        second.retry_policy.max_attempts, 3,
        "retryable=true → 3 deneme"
    );
    assert_ne!(
        first.id, second.id,
        "her çalıştırma benzersiz TaskId almalı"
    );
}

#[tokio::test]
async fn nested_workflow_node_fails_loudly_instead_of_being_skipped() {
    let h = harness(|_| Behaviour::Complete, 10, true);
    let mut s = step("w", "w", vec![], false);
    s.kind = "workflow".to_string();
    let err = run(&h, &dsl(vec![s]))
        .await
        .expect_err("sessizce atlanmamalı");
    assert!(err.contains("iç içe"), "{err}");
}

// ── StepDsl::with_module_ref ──────────────────────────────

#[test]
fn with_module_ref_splits_hash_and_export() {
    let hash = "cd".repeat(32);
    let s = StepDsl {
        id: "a".into(),
        name: "a".into(),
        kind: "wasm".into(),
        entrypoint: Some(format!("{hash}#main")),
        depends_on: vec![],
        retryable: false,
        labels: HashMap::new(),
    }
    .with_module_ref();

    assert_eq!(s.entrypoint.as_deref(), Some("main"));
    assert_eq!(s.labels.get("module_hash"), Some(&hash));
}

#[test]
fn with_module_ref_leaves_plain_entrypoints_untouched() {
    let s = StepDsl {
        id: "a".into(),
        name: "a".into(),
        kind: "wasm".into(),
        entrypoint: Some("main".into()),
        depends_on: vec![],
        retryable: false,
        labels: HashMap::new(),
    }
    .with_module_ref();

    assert_eq!(s.entrypoint.as_deref(), Some("main"));
    assert!(s.labels.is_empty());
}
