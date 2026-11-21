// ============================================================
// benches/runtime_bench.rs  (v3 — güncel mimariye göre yeniden tasarım)
//
// v2 yalnızca kuyruk, retry gecikmesi ve serde'yi ölçüyordu. Bu sürüm
// çalışma zamanının sıcak yollarını katman katman kapsar:
//
//   1. task_queue      4-tier kuyruk: boyut ölçekleme, karışık öncelik,
//                      çok üreticili çekişme (multi-thread tokio)
//   2. scheduler       Scheduler::submit → kuyruk
//   3. backpressure    semaphore acquire (çekişmesiz / çekişmeli)
//   4. retry           next_delay, classify, should_retry
//   5. events_metrics  EventBus::publish (abone sayısına göre),
//                      RuntimeMetrics::process_event / snapshot
//   6. task_serde      JSON vs MessagePack, etiket sayısına göre (bayt/sn)
//   7. security        CommandPolicy::assess, path_confinement
//
// Çalıştırma (Termux, kısa):
//   CARGO_PROFILE_BENCH_LTO=false CARGO_PROFILE_BENCH_CODEGEN_UNITS=16 \
//     cargo bench --bench runtime_bench -- --quick
//
// Tek grup:      cargo bench --bench runtime_bench -- task_queue
// Tam ölçüm:     cargo bench --bench runtime_bench
// Karşılaştırma: cargo bench --bench runtime_bench -- --save-baseline onceki
//                (değişiklikten sonra) ... -- --baseline onceki
// ============================================================

use std::collections::HashMap;
use std::hint::black_box;
use std::sync::Arc;
use std::time::Duration;

use chrono::Utc;
use criterion::{BatchSize, BenchmarkId, Criterion, Throughput, criterion_group, criterion_main};
use uuid::Uuid;

use mekanzeka::errors::wasm::WasmError;
use mekanzeka::events::bus::{EventBus, SystemEvent};
use mekanzeka::events::task::TaskEvent;
use mekanzeka::metrics::runtime::RuntimeMetrics;
use mekanzeka::runtime::backpressure::BackpressureController;
use mekanzeka::runtime::scheduler::Scheduler;
use mekanzeka::security::command_policy::CommandPolicy;
use mekanzeka::security::path_confinement;
use mekanzeka::task::priority::TaskPriority;
use mekanzeka::task::queue::PriorityTaskQueue;
use mekanzeka::task::retry::RetryPolicy;
use mekanzeka::task::task::{TaskDefinition, TaskMetadata, TaskState};
use mekanzeka::types::ids::TaskId;

// ── Ortak yardımcılar ─────────────────────────────────────

const PRIORITIES: [TaskPriority; 4] = [
    TaskPriority::Low,
    TaskPriority::Normal,
    TaskPriority::High,
    TaskPriority::Critical,
];

fn make_task_with(priority: TaskPriority, labels: usize) -> TaskDefinition {
    let labels: HashMap<String, String> = (0..labels)
        .map(|i| (format!("label-{i}"), format!("value-{i}-xxxxxxxx")))
        .collect();
    TaskDefinition {
        id: TaskId(Uuid::new_v4()),
        parent: None,
        orchestration: None,
        priority,
        deadline: None,
        timeout_ms: 5000,
        retry_policy: RetryPolicy {
            max_attempts: 3,
            base_delay_ms: 100,
            max_delay_ms: 10_000,
            jitter: false,
        },
        metadata: TaskMetadata { labels },
        wasm_module_hash: [0xABu8; 32],
        entrypoint: "main".to_string(),
        state: TaskState::Queued,
        created_at: Utc::now(),
        updated_at: Utc::now(),
    }
}

fn make_task(priority: TaskPriority) -> TaskDefinition {
    make_task_with(priority, 0)
}

fn tasks(n: usize, mixed: bool) -> Vec<TaskDefinition> {
    (0..n)
        .map(|i| {
            let p = if mixed {
                PRIORITIES[i % 4]
            } else {
                TaskPriority::Normal
            };
            make_task(p)
        })
        .collect()
}

fn rt_single() -> tokio::runtime::Runtime {
    tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .unwrap()
}

fn rt_multi(workers: usize) -> tokio::runtime::Runtime {
    tokio::runtime::Builder::new_multi_thread()
        .worker_threads(workers)
        .enable_all()
        .build()
        .unwrap()
}

// ── 1. Kuyruk ─────────────────────────────────────────────

fn bench_queue(c: &mut Criterion) {
    let rt = rt_single();
    let mut group = c.benchmark_group("task_queue");

    // Boyuta göre ölçekleme; görev üretimi ölçümün dışında (iter_batched).
    for n in [1usize, 100, 1_000] {
        group.throughput(Throughput::Elements(n as u64));

        group.bench_with_input(
            BenchmarkId::new("push_pop_same_priority", n),
            &n,
            |b, &n| {
                b.to_async(&rt).iter_batched(
                    || tasks(n, false),
                    |batch| async move {
                        let q = PriorityTaskQueue::new();
                        for t in batch {
                            q.push(t).await.unwrap();
                        }
                        for _ in 0..n {
                            black_box(q.pop().await.unwrap());
                        }
                    },
                    BatchSize::SmallInput,
                )
            },
        );

        group.bench_with_input(
            BenchmarkId::new("push_pop_mixed_priority", n),
            &n,
            |b, &n| {
                b.to_async(&rt).iter_batched(
                    || tasks(n, true),
                    |batch| async move {
                        let q = PriorityTaskQueue::new();
                        for t in batch {
                            q.push(t).await.unwrap();
                        }
                        // Çıkış sırası Critical → High → Normal → Low olmalı.
                        for _ in 0..n {
                            black_box(q.pop().await.unwrap().priority);
                        }
                    },
                    BatchSize::SmallInput,
                )
            },
        );
    }

    // Sabit derinlikte push+pop (kuyruk hiç boşalmaz): kararlı durum maliyeti.
    group.throughput(Throughput::Elements(1));
    group.bench_function("steady_state_depth_1000", |b| {
        let q = PriorityTaskQueue::new();
        rt.block_on(async {
            for t in tasks(1_000, true) {
                q.push(t).await.unwrap();
            }
        });
        b.to_async(&rt).iter_batched(
            || make_task(TaskPriority::High),
            |t| {
                let q = &q;
                async move {
                    q.push(t).await.unwrap();
                    black_box(q.pop().await.unwrap());
                }
            },
            BatchSize::SmallInput,
        )
    });

    // İzleme çağrıları (4 kilit).
    group.bench_function("distribution_depth_1000", |b| {
        let q = PriorityTaskQueue::new();
        rt.block_on(async {
            for t in tasks(1_000, true) {
                q.push(t).await.unwrap();
            }
        });
        b.to_async(&rt)
            .iter(|| async { black_box(q.distribution().await) })
    });

    group.finish();

    // Çok üreticili çekişme: P üretici, 1 tüketici, gerçek çok iş parçacığı.
    let rt = rt_multi(4);
    let mut group = c.benchmark_group("task_queue_contention");
    const PER_PRODUCER: usize = 250;

    for producers in [1usize, 2, 4] {
        let total = producers * PER_PRODUCER;
        group.throughput(Throughput::Elements(total as u64));
        group.bench_with_input(
            BenchmarkId::new("producers_1_consumer", producers),
            &producers,
            |b, &producers| {
                b.to_async(&rt).iter_batched(
                    || {
                        (0..producers)
                            .map(|_| tasks(PER_PRODUCER, true))
                            .collect::<Vec<_>>()
                    },
                    |batches| async move {
                        let q = Arc::new(PriorityTaskQueue::new());
                        let mut handles = Vec::with_capacity(batches.len());
                        for batch in batches {
                            let q = Arc::clone(&q);
                            handles.push(tokio::spawn(async move {
                                for t in batch {
                                    q.push(t).await.unwrap();
                                }
                            }));
                        }
                        for _ in 0..total {
                            black_box(q.pop().await.unwrap());
                        }
                        for h in handles {
                            h.await.unwrap();
                        }
                    },
                    BatchSize::SmallInput,
                )
            },
        );
    }
    group.finish();
}

// ── 2. Scheduler ──────────────────────────────────────────

fn bench_scheduler(c: &mut Criterion) {
    let rt = rt_single();
    let mut group = c.benchmark_group("scheduler");
    group.throughput(Throughput::Elements(100));

    group.bench_function("submit_100", |b| {
        b.to_async(&rt).iter_batched(
            || tasks(100, true),
            |batch| async move {
                let scheduler = Scheduler::new(Arc::new(PriorityTaskQueue::new()));
                for t in batch {
                    scheduler.submit(t).await;
                }
            },
            BatchSize::SmallInput,
        )
    });
    group.finish();
}

// ── 3. Backpressure ───────────────────────────────────────

fn bench_backpressure(c: &mut Criterion) {
    let rt = rt_single();
    let mut group = c.benchmark_group("backpressure");

    group.throughput(Throughput::Elements(1));
    group.bench_function("acquire_release_uncontended", |b| {
        let bp = BackpressureController::new(64);
        b.to_async(&rt).iter(|| async {
            let permit = bp.acquire().await;
            black_box(&permit);
        })
    });

    group.bench_function("available", |b| {
        let bp = BackpressureController::new(64);
        b.iter(|| black_box(bp.available()))
    });

    // 4 izin, 64 görev: izin beklemenin (sıraya girmenin) maliyeti.
    let rt = rt_multi(4);
    group.throughput(Throughput::Elements(64));
    group.bench_function("contended_64_tasks_4_permits", |b| {
        b.to_async(&rt).iter(|| async {
            let bp = BackpressureController::new(4);
            let mut handles = Vec::with_capacity(64);
            for _ in 0..64 {
                let bp = bp.clone();
                handles.push(tokio::spawn(async move {
                    let _permit = bp.acquire().await;
                    tokio::task::yield_now().await;
                }));
            }
            for h in handles {
                h.await.unwrap();
            }
        })
    });
    group.finish();
}

// ── 4. Retry ──────────────────────────────────────────────

fn bench_retry(c: &mut Criterion) {
    let mut group = c.benchmark_group("retry");

    for jitter in [false, true] {
        let policy = RetryPolicy {
            max_attempts: 10,
            base_delay_ms: 100,
            max_delay_ms: 30_000,
            jitter,
        };
        for attempt in [1u32, 5, 16, 40] {
            group.bench_with_input(
                BenchmarkId::new(format!("next_delay_jitter_{jitter}"), attempt),
                &attempt,
                |b, &attempt| b.iter(|| policy.next_delay(black_box(attempt))),
            );
        }
    }

    let policy = RetryPolicy {
        max_attempts: 3,
        base_delay_ms: 100,
        max_delay_ms: 10_000,
        jitter: false,
    };
    let retryable = WasmError::ExecutionFailure {
        message: "boom".to_string(),
    };
    let permanent = WasmError::CapabilityDenied;

    group.bench_function("should_retry_retryable", |b| {
        b.iter(|| policy.should_retry(black_box(1), black_box(&retryable)))
    });
    group.bench_function("should_retry_permanent", |b| {
        b.iter(|| policy.should_retry(black_box(1), black_box(&permanent)))
    });
    group.bench_function("should_retry_limit_reached", |b| {
        b.iter(|| policy.should_retry(black_box(3), black_box(&retryable)))
    });
    group.bench_function("classify_wasm_error", |b| {
        b.iter(|| RetryPolicy::classify_wasm_error(black_box(&retryable)))
    });
    group.finish();
}

// ── 5. Olay veriyolu ve metrikler ─────────────────────────

fn bench_events_metrics(c: &mut Criterion) {
    let mut group = c.benchmark_group("events_metrics");
    group.throughput(Throughput::Elements(1));

    let queued = SystemEvent::Task(TaskEvent::TaskQueued {
        task_id: TaskId(Uuid::new_v4()),
    });

    for subscribers in [0usize, 1, 4] {
        group.bench_with_input(
            BenchmarkId::new("bus_publish_subscribers", subscribers),
            &subscribers,
            |b, &subscribers| {
                let bus = EventBus::new(1024);
                // Abone alıcıları canlı tutulur; tüketilmez → kanal döner (en kötü durum).
                let _receivers: Vec<_> = (0..subscribers).map(|_| bus.subscribe()).collect();
                b.iter(|| bus.publish(black_box(queued.clone())))
            },
        );
    }

    let metrics = RuntimeMetrics::new();
    let completed = SystemEvent::Task(TaskEvent::TaskCompleted {
        task_id: TaskId(Uuid::new_v4()),
    });
    let started = SystemEvent::Task(TaskEvent::TaskStarted {
        task_id: TaskId(Uuid::new_v4()),
    });
    group.bench_function("metrics_process_event_counted", |b| {
        b.iter(|| metrics.process_event(black_box(&completed)))
    });
    group.bench_function("metrics_process_event_ignored", |b| {
        b.iter(|| metrics.process_event(black_box(&started)))
    });
    group.bench_function("metrics_snapshot", |b| {
        b.iter(|| black_box(metrics.snapshot()))
    });
    group.finish();
}

// ── 6. Serde: JSON vs MessagePack ─────────────────────────

fn bench_serde(c: &mut Criterion) {
    let mut group = c.benchmark_group("task_serde");

    for labels in [0usize, 8, 64] {
        let task = make_task_with(TaskPriority::High, labels);
        let json = serde_json::to_string(&task).unwrap();
        let msgpack = rmp_serde::to_vec_named(&task).unwrap();

        println!(
            "payload[{labels} etiket]: JSON={} B, MsgPack={} B ({:.0}% küçük)",
            json.len(),
            msgpack.len(),
            (1.0 - msgpack.len() as f64 / json.len() as f64) * 100.0
        );

        group.throughput(Throughput::Bytes(json.len() as u64));
        group.bench_with_input(BenchmarkId::new("json_serialize", labels), &task, |b, t| {
            b.iter(|| serde_json::to_string(black_box(t)).unwrap())
        });
        group.bench_with_input(
            BenchmarkId::new("json_deserialize", labels),
            &json,
            |b, s| b.iter(|| serde_json::from_str::<TaskDefinition>(black_box(s)).unwrap()),
        );

        group.throughput(Throughput::Bytes(msgpack.len() as u64));
        group.bench_with_input(
            BenchmarkId::new("msgpack_serialize", labels),
            &task,
            |b, t| b.iter(|| rmp_serde::to_vec_named(black_box(t)).unwrap()),
        );
        group.bench_with_input(
            BenchmarkId::new("msgpack_deserialize", labels),
            &msgpack,
            |b, m| b.iter(|| rmp_serde::from_slice::<TaskDefinition>(black_box(m)).unwrap()),
        );
    }
    group.finish();
}

// ── 7. Güvenlik: komut politikası ve yol hapsi ────────────

fn args(items: &[&str]) -> Vec<String> {
    items.iter().map(|s| s.to_string()).collect()
}

fn bench_security(c: &mut Criterion) {
    let mut group = c.benchmark_group("security");
    group.throughput(Throughput::Elements(1));

    let policy = CommandPolicy::default_policy();
    let deny = args(&["bash", "-c", "echo hi"]);
    let ask = args(&["bilinmeyen-program", "arg"]);
    let allow = args(&["git", "status"]);

    group.bench_function("command_policy_deny", |b| {
        b.iter(|| black_box(policy.assess(black_box(&deny))))
    });
    group.bench_function("command_policy_ask", |b| {
        b.iter(|| black_box(policy.assess(black_box(&ask))))
    });
    group.bench_function("command_policy_allow_candidate", |b| {
        b.iter(|| black_box(policy.assess(black_box(&allow))))
    });

    // Gerçek dosya sistemi: canonicalize çağrıları baskın maliyettir.
    let dir = tempfile::tempdir().unwrap();
    let root = dir.path();
    std::fs::create_dir_all(root.join("src/alt")).unwrap();
    std::fs::write(root.join("src/a.txt"), b"x").unwrap();

    let inside = args(&["cat", "src/a.txt"]);
    let many = args(&["ls", "src", "src/alt", "src/a.txt", "-la"]);
    let escape = args(&["cat", "../../etc/passwd"]);

    group.bench_function("path_confinement_inside", |b| {
        b.iter(|| path_confinement::check_arguments(black_box(root), black_box(&inside)).is_ok())
    });
    group.bench_function("path_confinement_many_args", |b| {
        b.iter(|| path_confinement::check_arguments(black_box(root), black_box(&many)).is_ok())
    });
    group.bench_function("path_confinement_escape_rejected", |b| {
        b.iter(|| path_confinement::check_arguments(black_box(root), black_box(&escape)).is_err())
    });
    group.finish();
}

// Termux dostu varsayılanlar: kısa ısınma/ölçüm, az örnek.
// Daha kesin sonuç için komut satırında geçersiz kılınabilir:
//   -- --sample-size 100 --measurement-time 10
fn config() -> Criterion {
    Criterion::default()
        .sample_size(30)
        .warm_up_time(Duration::from_millis(500))
        .measurement_time(Duration::from_secs(3))
}

criterion_group! {
    name = benches;
    config = config();
    targets =
        bench_queue,
        bench_scheduler,
        bench_backpressure,
        bench_retry,
        bench_events_metrics,
        bench_serde,
        bench_security,
}
criterion_main!(benches);
