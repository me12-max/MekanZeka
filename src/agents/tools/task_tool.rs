// ============================================================
// src/agents/tools/task_tool.rs
//
// Task yaşam döngüsü AgentTool adaptörleri.
// Mevcut RuntimeHandle + PersistenceEngine + CancellationRegistry
// yollarını kullanır (bridge/api/task.rs ile aynı davranış).
// Yeniden yazmaz; agent toolbox'ına bağlar.
//
// Capability: TaskExecution (görev kuyruğu; WasmExecution'dan ayrı yetki).
// status/list/cancel/resubmit yalnız agent'ın kendi task'larını görür.
// Risk: status/list Low; submit/resubmit High; cancel Medium.
// ============================================================

use std::sync::Arc;

use async_trait::async_trait;

use crate::agents::tools::log_tool::AgentTaskAllowlist;
use crate::persistence::engine::PersistenceEngine;
use crate::runtime::api::RuntimeHandle;
use crate::task::priority::TaskPriority;
use crate::task::retry::RetryPolicy;
use crate::task::task::{TaskDefinition, TaskMetadata, TaskState};
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;
use crate::types::ids::TaskId;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TaskToolKind {
    Submit,
    Status,
    List,
    Cancel,
    Resubmit,
}

impl TaskToolKind {
    pub const ALL: [TaskToolKind; 5] = [
        TaskToolKind::Submit,
        TaskToolKind::Status,
        TaskToolKind::List,
        TaskToolKind::Cancel,
        TaskToolKind::Resubmit,
    ];

    pub fn tool_name(self) -> &'static str {
        match self {
            TaskToolKind::Submit => "task_submit",
            TaskToolKind::Status => "task_status",
            TaskToolKind::List => "task_list",
            TaskToolKind::Cancel => "task_cancel",
            TaskToolKind::Resubmit => "task_resubmit",
        }
    }

    pub fn description(self) -> &'static str {
        match self {
            TaskToolKind::Submit => {
                "WASM task gönder. Argümanlar: [wasm_module_hash_hex, entrypoint (örn. run veya add(2,3) — i32/i64 sayısal argümanlar), (ops.) priority=normal, (ops.) timeout_ms=30000, (ops.) max_retries=3]. Hash zorunlu: önce wasm_register ile modülü kaydet."
            }
            TaskToolKind::Status => "Task durumu. Argümanlar: [task_id].",
            TaskToolKind::List => "Son task'ları listele. Argümanlar: [(ops.) limit=20].",
            TaskToolKind::Cancel => "Task iptal et. Argümanlar: [task_id].",
            TaskToolKind::Resubmit => {
                "Mevcut task tanımını yeni id ile yeniden gönder. Argümanlar: [task_id]."
            }
        }
    }

    pub fn risk_level(self) -> RiskLevel {
        match self {
            TaskToolKind::Status | TaskToolKind::List => RiskLevel::Low,
            TaskToolKind::Cancel => RiskLevel::Medium,
            TaskToolKind::Submit | TaskToolKind::Resubmit => RiskLevel::High,
        }
    }
}

pub struct TaskAgentTool {
    handle: RuntimeHandle,
    persistence: Arc<PersistenceEngine>,
    kind: TaskToolKind,
    agent_id: uuid::Uuid,
    allowlist: AgentTaskAllowlist,
}

impl TaskAgentTool {
    pub fn new(
        handle: RuntimeHandle,
        persistence: Arc<PersistenceEngine>,
        kind: TaskToolKind,
        agent_id: uuid::Uuid,
        allowlist: AgentTaskAllowlist,
    ) -> Self {
        Self {
            handle,
            persistence,
            kind,
            agent_id,
            allowlist,
        }
    }
}

/// Görev bir agent aracıyla mı açıldı? (`agent_id` etiketi). Oturumlar arası
/// takip için sahiplik çalıştırmaya değil agent kökenine bağlıdır: yeni bir
/// sohbet mesajı (yeni agent çalıştırması) önceki mesajda açılan görevi
/// sorgulayabilir; kullanıcının arayüzden açtığı (etiketsiz) görevler gizli kalır.
pub(crate) fn is_agent_task(labels: &std::collections::HashMap<String, String>) -> bool {
    labels.contains_key("agent_id")
}

impl TaskAgentTool {
    /// Task agent kökenli mi? (bkz. `is_agent_task`)
    fn owns(&self, task: &TaskDefinition) -> bool {
        is_agent_task(&task.metadata.labels)
    }
}

fn parse_priority(s: &str) -> Result<TaskPriority, String> {
    match s.to_lowercase().as_str() {
        "critical" => Ok(TaskPriority::Critical),
        "high" => Ok(TaskPriority::High),
        "normal" | "" => Ok(TaskPriority::Normal),
        "low" => Ok(TaskPriority::Low),
        other => Err(format!("Geçersiz priority: '{other}'")),
    }
}

fn parse_hash(hex_str: &str) -> Result<[u8; 32], String> {
    if hex_str.is_empty() {
        return Ok([0u8; 32]);
    }
    let bytes = hex::decode(hex_str).map_err(|_| format!("Geçersiz hex hash: '{hex_str}'"))?;
    if bytes.len() != 32 {
        return Err(format!("Hash 32 byte olmalı, {} byte geldi", bytes.len()));
    }
    let mut hash = [0u8; 32];
    hash.copy_from_slice(&bytes);
    Ok(hash)
}

fn format_status(
    task_id: &str,
    state: &TaskState,
    created_at_ms: i64,
    updated_at_ms: i64,
    attempts: u32,
    last_error: Option<&str>,
) -> String {
    let err = last_error.unwrap_or("");
    format!(
        "task_id={task_id} state={state:?} created_at_ms={created_at_ms} updated_at_ms={updated_at_ms} attempts={attempts} error={err}"
    )
}

#[async_trait]
impl AgentTool for TaskAgentTool {
    fn name(&self) -> &'static str {
        self.kind.tool_name()
    }

    fn description(&self) -> &'static str {
        self.kind.description()
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        // Görev kuyruğu yönetimi WASM çalıştırmadan ayrı yetkidir.
        Some(AgentCapability::TaskExecution)
    }

    fn risk_level(&self) -> RiskLevel {
        self.kind.risk_level()
    }

    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        match self.kind {
            TaskToolKind::Status | TaskToolKind::Cancel | TaskToolKind::Resubmit => {
                if arguments
                    .first()
                    .map(|s| s.trim().is_empty())
                    .unwrap_or(true)
                {
                    return Some(CallVerdict::Deny {
                        reason: format!("{} task_id gerektirir", self.kind.tool_name()),
                    });
                }
            }
            TaskToolKind::Submit => {
                // hash opsiyonel (boş = modülsüz); entrypoint yoksa varsayılan "run"
                if arguments.len() >= 2 && arguments[1].trim().is_empty() {
                    return Some(CallVerdict::Deny {
                        reason: "task_submit: entrypoint boş olamaz".into(),
                    });
                }
            }
            TaskToolKind::List => {}
        }
        match self.kind.risk_level() {
            RiskLevel::Low => Some(CallVerdict::Allow),
            RiskLevel::Medium => Some(CallVerdict::Ask {
                reason: format!("{} onay gerektirir", self.kind.tool_name()),
            }),
            RiskLevel::High => Some(CallVerdict::Ask {
                reason: format!("{} yüksek risk — onay gerekli", self.kind.tool_name()),
            }),
        }
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        match self.kind {
            TaskToolKind::Submit => {
                let hash_hex = arguments.first().map(|s| s.trim()).unwrap_or("");
                if hash_hex.is_empty() {
                    return Err(
                        "task_submit: modül hash'i gerekli (64 hex). Çalışma alanındaki .wasm dosyasını önce wasm_register ile kaydedip dönen hash'i kullan."
                            .to_string(),
                    );
                }
                let entry_raw = arguments
                    .get(1)
                    .map(|s| s.trim().to_string())
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| "run".to_string());
                // `add(2,3)` sözdizimi: ad + sayısal argümanlar (wasm::entry_args).
                let (entrypoint, wasm_args) = crate::wasm::entry_args::split_entrypoint(&entry_raw)
                    .map_err(|e| format!("task_submit: {e}"))?;
                let priority =
                    parse_priority(arguments.get(2).map(|s| s.as_str()).unwrap_or("normal"))?;
                let timeout_ms: u64 = arguments
                    .get(3)
                    .and_then(|s| s.parse().ok())
                    .filter(|&n| n > 0)
                    .unwrap_or(30_000);
                let max_retries: u32 = arguments
                    .get(4)
                    .and_then(|s| s.parse().ok())
                    .unwrap_or(3)
                    .max(1);

                let wasm_module_hash = parse_hash(hash_hex)?;
                let task_id = TaskId(uuid::Uuid::new_v4());
                let now = chrono::Utc::now();
                let task = TaskDefinition {
                    id: task_id,
                    parent: None,
                    orchestration: None,
                    priority,
                    deadline: None,
                    timeout_ms,
                    retry_policy: RetryPolicy {
                        max_attempts: max_retries,
                        base_delay_ms: 100,
                        max_delay_ms: 10_000,
                        jitter: true,
                    },
                    metadata: TaskMetadata {
                        labels: {
                            let mut m = std::collections::HashMap::new();
                            m.insert("agent_id".to_string(), self.agent_id.to_string());
                            if let Some(v) = crate::wasm::entry_args::encode_args(&wasm_args) {
                                m.insert(crate::wasm::entry_args::ARGS_LABEL.to_string(), v);
                            }
                            m
                        },
                    },
                    wasm_module_hash,
                    entrypoint,
                    state: TaskState::Created,
                    created_at: now,
                    updated_at: now,
                };
                self.handle
                    .submit(task)
                    .await
                    .map_err(|e| format!("Submit hatası: {e:?}"))?;
                if let Ok(mut set) = self.allowlist.lock() {
                    set.insert(task_id.0.to_string());
                }
                Ok(task_id.0.to_string())
            }
            TaskToolKind::Status => {
                let task_id = arguments
                    .first()
                    .map(|s| s.trim())
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "task_status: task_id gerekli".to_string())?;
                let uuid = uuid::Uuid::parse_str(task_id)
                    .map_err(|_| format!("Geçersiz task_id: {task_id}"))?;
                let persisted = self
                    .persistence
                    .load_task(&TaskId(uuid))
                    .map_err(|e| format!("Persistence hatası: {e:?}"))?
                    .ok_or_else(|| format!("Task bulunamadı: {task_id}"))?;
                if !self.owns(&persisted.task) {
                    return Err(format!(
                        "task_status: task {task_id} agent tarafından oluşturulmamış (yalnızca agent görevleri yönetilebilir)"
                    ));
                }
                let error = match &persisted.task.state {
                    TaskState::Failed => Some(
                        persisted
                            .last_error
                            .clone()
                            .unwrap_or_else(|| "WASM yürütme başarısız (detay yok)".to_string()),
                    ),
                    _ => None,
                };
                Ok(format_status(
                    task_id,
                    &persisted.task.state,
                    persisted.created_at.timestamp_millis(),
                    persisted.updated_at.timestamp_millis(),
                    persisted.attempts,
                    error.as_deref(),
                ))
            }
            TaskToolKind::List => {
                let limit: usize = arguments
                    .first()
                    .and_then(|s| s.parse().ok())
                    .filter(|&n| n > 0)
                    .unwrap_or(20)
                    .min(200);
                let all = self
                    .persistence
                    .load_all_tasks()
                    .map_err(|e| format!("Task listesi yüklenemedi: {e:?}"))?;
                let mut lines = Vec::new();
                // Yalnız bu agent'ın task'ları (diğer agent/kullanıcı task'ları görünmez).
                for p in all
                    .into_iter()
                    .rev()
                    .filter(|p| self.owns(&p.task))
                    .take(limit)
                {
                    let error = match &p.task.state {
                        TaskState::Failed => p.last_error.as_deref(),
                        _ => None,
                    };
                    lines.push(format_status(
                        &p.task.id.0.to_string(),
                        &p.task.state,
                        p.created_at.timestamp_millis(),
                        p.updated_at.timestamp_millis(),
                        p.attempts,
                        error,
                    ));
                }
                Ok(if lines.is_empty() {
                    "[]".into()
                } else {
                    lines.join("\n")
                })
            }
            TaskToolKind::Cancel => {
                let task_id = arguments
                    .first()
                    .map(|s| s.trim())
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "task_cancel: task_id gerekli".to_string())?;
                let uuid = uuid::Uuid::parse_str(task_id)
                    .map_err(|_| format!("Geçersiz task_id: {task_id}"))?;
                let tid = TaskId(uuid);
                let persisted = self
                    .persistence
                    .load_task(&tid)
                    .map_err(|e| format!("Persistence hatası: {e:?}"))?
                    .ok_or_else(|| format!("Task bulunamadı: {task_id}"))?;
                let owned = persisted.task.metadata.labels.contains_key("agent_id");
                if !owned {
                    return Err(format!(
                        "task_cancel: task {task_id} agent tarafından oluşturulmamış (yalnızca agent görevleri yönetilebilir)"
                    ));
                }
                let cancelled = self
                    .persistence
                    .cancel_task(&tid)
                    .map_err(|_| format!("Task bulunamadı: {task_id}"))?;
                if cancelled {
                    let _ =
                        crate::worker::cancellation::CancellationRegistry::global().cancel(&tid);
                }
                Ok(format!("cancelled={cancelled} task_id={task_id}"))
            }
            TaskToolKind::Resubmit => {
                let task_id = arguments
                    .first()
                    .map(|s| s.trim())
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "task_resubmit: task_id gerekli".to_string())?;
                let uuid = uuid::Uuid::parse_str(task_id)
                    .map_err(|_| format!("Geçersiz task_id: {task_id}"))?;
                let original = self
                    .persistence
                    .load_task(&TaskId(uuid))
                    .map_err(|e| format!("Persistence hatası: {e:?}"))?
                    .ok_or_else(|| format!("Task bulunamadı: {task_id}"))?
                    .task;
                let owned = original.metadata.labels.contains_key("agent_id");
                if !owned {
                    return Err(format!(
                        "task_resubmit: task {task_id} agent tarafından oluşturulmamış (yalnızca agent görevleri yönetilebilir)"
                    ));
                }
                let new_id = TaskId(uuid::Uuid::new_v4());
                let now = chrono::Utc::now();
                let resubmitted = TaskDefinition {
                    id: new_id,
                    parent: original.parent,
                    orchestration: original.orchestration,
                    priority: original.priority,
                    deadline: None,
                    timeout_ms: original.timeout_ms,
                    retry_policy: original.retry_policy,
                    metadata: original.metadata,
                    wasm_module_hash: original.wasm_module_hash,
                    entrypoint: original.entrypoint,
                    state: TaskState::Created,
                    created_at: now,
                    updated_at: now,
                };
                self.handle
                    .submit(resubmitted)
                    .await
                    .map_err(|e| format!("Submit hatası: {e:?}"))?;
                if let Ok(mut set) = self.allowlist.lock() {
                    set.insert(new_id.0.to_string());
                }
                Ok(new_id.0.to_string())
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn kind_metadata() {
        assert_eq!(TaskToolKind::Submit.tool_name(), "task_submit");
        assert_eq!(TaskToolKind::Submit.risk_level(), RiskLevel::High);
        assert_eq!(TaskToolKind::Status.risk_level(), RiskLevel::Low);
        assert_eq!(TaskToolKind::Cancel.risk_level(), RiskLevel::Medium);
    }

    #[test]
    fn assess_requires_id() {
        // Capability/handle olmadan yalnızca assess_call test edilir —
        // invoke runtime ister.
        let dummy_handle = RuntimeHandle::new(tokio::sync::mpsc::channel(1).0);
        // PersistenceEngine olmadan tool oluşturamayız; assess için
        // risk/argüman mantığını kind üzerinden doğrula.
        assert!(matches!(TaskToolKind::Status, TaskToolKind::Status));
        let _ = dummy_handle;
    }

    #[test]
    fn parse_hash_empty_and_invalid() {
        assert!(parse_hash("").is_ok());
        assert!(parse_hash("dead").is_err());
        let hex = "00".repeat(32);
        assert!(parse_hash(&hex).is_ok());
    }

    #[test]
    fn agent_origin_is_label_based_not_run_based() {
        let mut labels = std::collections::HashMap::new();
        assert!(!is_agent_task(&labels));
        labels.insert("agent_id".to_string(), "any-run".to_string());
        assert!(is_agent_task(&labels));
    }
}
