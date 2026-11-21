// ============================================================
// src/workflows/executor.rs  (v3)
//
// Workflow düğümlerinin GERÇEK yürütülmesi.
//
// v2'ye göre düzeltmeler:
//
//  1. Wasm/Task/Plugin/RemoteTask düğümleri artık task'ı kuyruğa atıp
//     hemen "tamamlandı" saymaz: `RuntimeHandle::submit_and_wait()` ile
//     task'ın sonucunu BEKLER. Başarısız/iptal/zaman aşımı → düğüm (ve
//     varsayılan olarak workflow) başarısız olur; bağımlı düğümler
//     ancak öncüllerinin gerçekten bitmesinden sonra başlar.
//  2. Task artık geçerli bir modülle çalışır: `module_hash` etiketi
//     (64 haneli hex) okunur. Eskiden hash hep [0;32] idi → WASM motoru
//     her task'ı "empty wasm_module_hash" ile reddediyordu.
//  3. `entrypoint` etiketi kullanılır (eskiden düğüm ADI entrypoint'ti).
//  4. Her çalıştırmada benzersiz TaskId (eskiden düğüm id'si: aynı graph
//     iki kez çalıştırılınca kayıtlar çakışırdı).
//  5. `retryable=false` düğümler yeniden denenmez (max_attempts = 0).
//  6. Aynı seviyedeki hazır düğümler PARALEL çalışır.
//  7. İç içe Workflow düğümü artık sessizce atlanmaz → açık hata.
//  8. AiInference hatası artık yutulmaz → düğüm hatası. Eski "atla"
//     davranışı isteyen düğüm `on_error=continue` etiketi koyar
//     (bu etiket her düğüm türü için geçerlidir).
//
// Düğüm etiketleri (StepDsl.labels):
//   module_hash : wasm modülünün 64 haneli hex hash'i (Wasm/Task/Plugin/Remote için ZORUNLU)
//   entrypoint  : modülün export'u (yoksa düğüm adı)
//   timeout_ms  : task başına süre (varsayılan 30000, en çok 300000)
//   on_error    : "continue" | "skip" → hata workflow'u durdurmaz
//
// Bilinen sınırlamalar:
//   * Düğümler arası VERİ akışı yok (task çıktısı saklanmıyor).
//   * Agent düğümü araçsız çalışır (tools = []): yalnızca akıl yürütür.
//   * RemoteTask düğümü şimdilik YEREL çalışır (uzak dağıtım yok; uyarı loglanır).
// ============================================================
use std::sync::Arc;
use std::time::Duration;

use tracing::{info, warn};
use uuid::Uuid;

use crate::agents::budget::AgentExecutionBudget;
use crate::agents::context::AgentContext;
use crate::agents::executor::AgentExecutor;
use crate::ai::inference::request::InferenceRequest;
use crate::ai::routing::router::ProviderRouter;
use crate::errors::runtime::RuntimeError;
use crate::orchestration::coordination::ExecutionCoordinator;
use crate::orchestration::graph::{ExecutionNode, ExecutionNodeKind};
use crate::runtime::api::RuntimeHandle;
use crate::task::priority::TaskPriority;
use crate::task::retry::RetryPolicy;
use crate::task::task::{TaskDefinition, TaskMetadata, TaskState};
use crate::types::ids::TaskId;
use crate::workflows::execution_graph::WorkflowExecutionGraph;

const DEFAULT_TASK_TIMEOUT_MS: u64 = 30_000;
const MAX_TASK_TIMEOUT_MS: u64 = 5 * 60 * 1000;
const RETRY_MAX_ATTEMPTS: u32 = 3;
const RETRY_BASE_DELAY_MS: u64 = 500;
const RETRY_MAX_DELAY_MS: u64 = 10_000;
/// Kuyrukta/worker'ı beklerken tanınan ek süre.
const QUEUE_WAIT_MARGIN: Duration = Duration::from_secs(60);

pub struct WorkflowExecutor {
    coordinator: ExecutionCoordinator,
    runtime: RuntimeHandle,
    ai_router: Arc<ProviderRouter>,
}

impl WorkflowExecutor {
    pub fn new(runtime: RuntimeHandle, ai_router: Arc<ProviderRouter>) -> Self {
        Self {
            coordinator: ExecutionCoordinator::new(),
            runtime,
            ai_router,
        }
    }

    pub async fn execute(&mut self, graph: WorkflowExecutionGraph) -> Result<(), RuntimeError> {
        info!(
            graph_id = %graph.id,
            node_count = graph.nodes.len(),
            "Workflow execution started"
        );

        loop {
            if self.coordinator.is_complete(&graph) {
                info!(graph_id = %graph.id, "Workflow complete");
                break;
            }

            let ready = self.coordinator.ready_nodes(&graph);

            if ready.is_empty() {
                warn!(
                    graph_id = %graph.id,
                    "Workflow deadlock: no ready nodes"
                );
                return Err(RuntimeError::OrchestrationFailure);
            }

            // Aynı seviyedeki hazır düğümler paralel çalışır.
            let this: &Self = self;
            let results = futures::future::join_all(
                ready
                    .iter()
                    .filter_map(|id| graph.nodes.iter().find(|n| n.id == *id))
                    .map(|node| async move { (node.id, this.run_node(node).await) }),
            )
            .await;

            let mut first_error: Option<RuntimeError> = None;
            for (node_id, outcome) in results {
                match outcome {
                    Ok(()) => self.coordinator.mark_completed(node_id),
                    Err(e) => {
                        if first_error.is_none() {
                            first_error = Some(e);
                        }
                    }
                }
            }
            if let Some(e) = first_error {
                return Err(e);
            }
        }

        Ok(())
    }

    /// Tek düğümü çalıştırır; `on_error=continue` etiketi hatayı yutar.
    async fn run_node(&self, node: &ExecutionNode) -> Result<(), RuntimeError> {
        info!(
            node_id = %node.id,
            kind = ?node.kind,
            name = %node.metadata.name,
            "Dispatching node"
        );

        match self.dispatch_node(node).await {
            Ok(()) => Ok(()),
            Err(e) if continue_on_error(node) => {
                warn!(
                    node_id = %node.id,
                    name = %node.metadata.name,
                    error = %e,
                    "Düğüm başarısız ama on_error=continue: workflow devam ediyor"
                );
                Ok(())
            }
            Err(e) => Err(e),
        }
    }

    async fn dispatch_node(&self, node: &ExecutionNode) -> Result<(), RuntimeError> {
        let node_id = node.id;
        let name = node.metadata.name.as_str();

        match node.kind {
            ExecutionNodeKind::Wasm | ExecutionNodeKind::Task => {
                self.run_task_node(node, TaskPriority::Normal).await
            }

            ExecutionNodeKind::Plugin => self.run_task_node(node, TaskPriority::Low).await,

            ExecutionNodeKind::RemoteTask => {
                warn!(
                    node_id = %node_id,
                    "RemoteTask: uzak dağıtım henüz yok, düğüm YEREL runtime'da çalıştırılıyor"
                );
                self.run_task_node(node, TaskPriority::Normal).await
            }

            ExecutionNodeKind::Agent => {
                let context = AgentContext {
                    agent_id: node_id,
                    execution_id: Uuid::new_v4(),
                    workflow_id: None,
                };

                let budget = AgentExecutionBudget {
                    max_tokens: 4096,
                    max_steps: 10,
                    max_runtime_seconds: 300,
                };

                // NOT: araçsız (tools = []) ve CapabilityEngine/RiskEngine'siz
                // çalışır; yalnızca akıl yürütebilir, araç çağıramaz.
                AgentExecutor::execute(
                    context,
                    name.to_string(),
                    budget,
                    vec![],
                    Some(self.ai_router.clone()),
                    None,
                    None,
                    None,
                    None,
                )
                .await?;

                info!(node_id = %node_id, "Agent node complete");
                Ok(())
            }

            ExecutionNodeKind::AiInference => {
                let request = InferenceRequest::new(name, 1024)
                    .with_system("You are an MekanZeka workflow assistant.");

                let response = self.ai_router.infer_active(request).await.map_err(|e| {
                    RuntimeError::TaskExecutionFailed {
                        message: format!("AiInference düğümü '{name}' başarısız: {e:?}"),
                    }
                })?;

                info!(
                    node_id = %node_id,
                    tokens = response.tokens_used,
                    "AiInference node complete"
                );
                Ok(())
            }

            ExecutionNodeKind::Workflow => Err(RuntimeError::TaskExecutionFailed {
                message: format!(
                    "iç içe workflow düğümü '{name}' henüz desteklenmiyor \
                     (sessizce atlamak yerine hata verildi)"
                ),
            }),
        }
    }

    /// Wasm tabanlı düğüm: task'ı gönder ve SONUCUNU bekle.
    async fn run_task_node(
        &self,
        node: &ExecutionNode,
        priority: TaskPriority,
    ) -> Result<(), RuntimeError> {
        let name = node.metadata.name.as_str();
        let labels = &node.metadata.labels;

        let module_hash = parse_module_hash(labels.get("module_hash").map(String::as_str))
            .map_err(|reason| RuntimeError::ValidationError(format!("düğüm '{name}': {reason}")))?;

        let entrypoint = labels
            .get("entrypoint")
            .cloned()
            .unwrap_or_else(|| name.to_string());

        let timeout_ms = labels
            .get("timeout_ms")
            .and_then(|v| v.parse::<u64>().ok())
            .filter(|v| *v > 0)
            .map(|v| v.min(MAX_TASK_TIMEOUT_MS))
            .unwrap_or(DEFAULT_TASK_TIMEOUT_MS);

        let max_attempts = if node.retryable {
            RETRY_MAX_ATTEMPTS
        } else {
            0
        };

        let mut task = build_task(priority, module_hash, entrypoint, timeout_ms, max_attempts);
        task.metadata
            .labels
            .insert("workflow_node_id".to_string(), node.id.to_string());
        task.metadata
            .labels
            .insert("workflow_node".to_string(), name.to_string());
        match node.kind {
            ExecutionNodeKind::Plugin => {
                task.metadata
                    .labels
                    .insert("node_type".to_string(), "plugin".to_string());
            }
            ExecutionNodeKind::RemoteTask => {
                task.metadata
                    .labels
                    .insert("remote".to_string(), "true".to_string());
            }
            _ => {}
        }

        let wait = wait_budget(timeout_ms, max_attempts);
        let task_uuid = task.id.0;

        self.runtime
            .submit_and_wait(task, wait)
            .await
            .map_err(|e| RuntimeError::TaskExecutionFailed {
                message: format!("düğüm '{name}' ({:?}) başarısız: {e}", node.kind),
            })?;

        info!(node_id = %node.id, task_id = %task_uuid, "{:?} node completed", node.kind);
        Ok(())
    }
}

// ── Yardımcılar ───────────────────────────────────────────

fn continue_on_error(node: &ExecutionNode) -> bool {
    node.metadata
        .labels
        .get("on_error")
        .map(|v| v.eq_ignore_ascii_case("continue") || v.eq_ignore_ascii_case("skip"))
        .unwrap_or(false)
}

/// 64 haneli hex → modül hash'i. Boş/sıfır/geçersiz hash AÇIK hata verir.
fn parse_module_hash(raw: Option<&str>) -> Result<[u8; 32], String> {
    let raw = raw
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .ok_or_else(|| {
            "'module_hash' etiketi yok (yüklü wasm modülünün 64 haneli hex hash'i gerekir)"
                .to_string()
        })?;

    if raw.len() != 64 || !raw.is_ascii() {
        return Err(format!(
            "'module_hash' 64 haneli hex olmalı (verilen uzunluk: {})",
            raw.len()
        ));
    }

    let mut out = [0u8; 32];
    for (i, byte) in out.iter_mut().enumerate() {
        *byte = u8::from_str_radix(&raw[i * 2..i * 2 + 2], 16)
            .map_err(|_| "'module_hash' geçerli hex değil".to_string())?;
    }

    if out == [0u8; 32] {
        return Err("'module_hash' tamamen sıfır olamaz".to_string());
    }
    Ok(out)
}

/// En kötü durumda (tüm denemeler + backoff + kuyruk beklemesi) toplam bekleme.
fn wait_budget(timeout_ms: u64, max_attempts: u32) -> Duration {
    let attempts = u64::from(max_attempts) + 1;
    let run = Duration::from_millis(timeout_ms).saturating_mul(attempts as u32);
    let backoff = Duration::from_millis(RETRY_MAX_DELAY_MS).saturating_mul(max_attempts);
    run.saturating_add(backoff)
        .saturating_add(QUEUE_WAIT_MARGIN)
}

/// Her çalıştırmada BENZERSİZ TaskId (düğüm id'si değil).
fn build_task(
    priority: TaskPriority,
    wasm_module_hash: [u8; 32],
    entrypoint: String,
    timeout_ms: u64,
    max_attempts: u32,
) -> TaskDefinition {
    TaskDefinition {
        id: TaskId(Uuid::new_v4()),
        parent: None,
        orchestration: None,
        priority,
        deadline: None,
        timeout_ms,
        retry_policy: RetryPolicy {
            max_attempts,
            base_delay_ms: RETRY_BASE_DELAY_MS,
            max_delay_ms: RETRY_MAX_DELAY_MS,
            jitter: true,
        },
        metadata: TaskMetadata {
            labels: std::collections::HashMap::new(),
        },
        wasm_module_hash,
        entrypoint,
        state: TaskState::Queued,
        created_at: chrono::Utc::now(),
        updated_at: chrono::Utc::now(),
    }
}
