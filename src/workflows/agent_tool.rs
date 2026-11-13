// ============================================================
// src/workflows/agent_tool.rs
//
// Workflow AgentTool adaptörleri — bridge/api/workflow.rs ile
// aynı DSL + WorkflowEngine::run_dsl yolunu kullanır.
// ============================================================

use std::sync::Arc;

use async_trait::async_trait;
use chrono::{DateTime, Utc};
use dashmap::DashMap;
use uuid::Uuid;

use crate::ai::routing::router::ProviderRouter;
use crate::runtime::api::RuntimeHandle;
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;
use crate::workflows::compiler::{StepDsl, WorkflowDsl};

/// In-memory workflow çalışma kaydı (bridge + agent toolbox).
/// `workflows` katmanında: agents → workflows döngüsü oluşmaz (executor zaten agents kullanır).
#[derive(Debug, Clone)]
pub struct WorkflowEntry {
    pub workflow_id: Uuid,
    pub name: String,
    pub status: String, // "running" | "completed" | "failed"
    pub error: Option<String>,
    pub started_at: DateTime<Utc>,
    pub finished_at: Option<DateTime<Utc>>,
}

pub type WorkflowRegistry = Arc<DashMap<Uuid, WorkflowEntry>>;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WorkflowToolKind {
    Start,
    Status,
    List,
}

impl WorkflowToolKind {
    pub const ALL: [WorkflowToolKind; 3] = [
        WorkflowToolKind::Start,
        WorkflowToolKind::Status,
        WorkflowToolKind::List,
    ];

    pub fn tool_name(self) -> &'static str {
        match self {
            WorkflowToolKind::Start => "workflow_start",
            WorkflowToolKind::Status => "workflow_status",
            WorkflowToolKind::List => "workflow_list",
        }
    }

    pub fn description(self) -> &'static str {
        match self {
            WorkflowToolKind::Start => {
                "Workflow başlat. Argümanlar: [name, steps_json]. steps_json: [{\"id\",\"name\",\"type\",\"entrypoint\"?,\"depends_on\"?,\"retryable\"?}]."
            }
            WorkflowToolKind::Status => "Workflow durumu. Argümanlar: [workflow_id].",
            WorkflowToolKind::List => "Workflow listesi. Argümanlar: [(ops.) limit=20].",
        }
    }

    pub fn risk_level(self) -> RiskLevel {
        match self {
            WorkflowToolKind::Start => RiskLevel::High,
            WorkflowToolKind::Status | WorkflowToolKind::List => RiskLevel::Low,
        }
    }
}

#[derive(Debug, serde::Deserialize)]
struct StepArg {
    id: String,
    name: String,
    #[serde(rename = "type", alias = "kind")]
    kind: String,
    #[serde(default)]
    entrypoint: Option<String>,
    #[serde(default)]
    depends_on: Vec<String>,
    #[serde(default)]
    retryable: bool,
}

pub struct WorkflowAgentTool {
    handle: RuntimeHandle,
    ai_router: Arc<ProviderRouter>,
    registry: WorkflowRegistry,
    kind: WorkflowToolKind,
}

impl WorkflowAgentTool {
    pub fn new(
        handle: RuntimeHandle,
        ai_router: Arc<ProviderRouter>,
        registry: WorkflowRegistry,
        kind: WorkflowToolKind,
    ) -> Self {
        Self {
            handle,
            ai_router,
            registry,
            kind,
        }
    }
}

#[async_trait]
impl AgentTool for WorkflowAgentTool {
    fn name(&self) -> &'static str {
        self.kind.tool_name()
    }

    fn description(&self) -> &'static str {
        self.kind.description()
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(AgentCapability::WorkflowExecution)
    }

    fn risk_level(&self) -> RiskLevel {
        self.kind.risk_level()
    }

    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        match self.kind {
            WorkflowToolKind::Start => {
                if arguments
                    .first()
                    .map(|s| s.trim().is_empty())
                    .unwrap_or(true)
                {
                    return Some(CallVerdict::Deny {
                        reason: "workflow_start: name gerekli".into(),
                    });
                }
                if arguments
                    .get(1)
                    .map(|s| s.trim().is_empty())
                    .unwrap_or(true)
                {
                    return Some(CallVerdict::Deny {
                        reason: "workflow_start: steps_json gerekli".into(),
                    });
                }
                Some(CallVerdict::Ask {
                    reason: "workflow_start yüksek risk — onay gerekli".into(),
                })
            }
            WorkflowToolKind::Status => {
                if arguments
                    .first()
                    .map(|s| s.trim().is_empty())
                    .unwrap_or(true)
                {
                    return Some(CallVerdict::Deny {
                        reason: "workflow_status: workflow_id gerekli".into(),
                    });
                }
                Some(CallVerdict::Allow)
            }
            WorkflowToolKind::List => Some(CallVerdict::Allow),
        }
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        match self.kind {
            WorkflowToolKind::Start => {
                let name = arguments
                    .first()
                    .map(|s| s.trim().to_string())
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "workflow_start: name gerekli".to_string())?;
                let steps_json = arguments
                    .get(1)
                    .map(|s| s.as_str())
                    .ok_or_else(|| "workflow_start: steps_json gerekli".to_string())?;
                let step_args: Vec<StepArg> = serde_json::from_str(steps_json)
                    .map_err(|e| format!("steps_json parse hatası: {e}"))?;
                if step_args.is_empty() {
                    return Err("workflow_start: en az bir adım gerekli".into());
                }

                let dsl_steps: Vec<StepDsl> = step_args
                    .into_iter()
                    .map(|s| {
                        StepDsl {
                            id: s.id,
                            name: s.name,
                            kind: s.kind,
                            entrypoint: s.entrypoint,
                            depends_on: s.depends_on,
                            retryable: s.retryable,
                            labels: Default::default(),
                        }
                        .with_module_ref()
                    })
                    .collect();

                let dsl = WorkflowDsl {
                    name: name.clone(),
                    version: Some(1),
                    steps: dsl_steps,
                };

                let workflow_id = Uuid::new_v4();
                let started_at = chrono::Utc::now();
                self.registry.insert(
                    workflow_id,
                    WorkflowEntry {
                        workflow_id,
                        name: name.clone(),
                        status: "running".into(),
                        error: None,
                        started_at,
                        finished_at: None,
                    },
                );

                let registry = self.registry.clone();
                let runtime = self.handle.clone();
                let ai_router = self.ai_router.clone();
                tokio::spawn(async move {
                    let result =
                        crate::workflows::engine::WorkflowEngine::run_dsl(&dsl, runtime, ai_router)
                            .await;
                    let finished_at = chrono::Utc::now();
                    if let Some(mut entry) = registry.get_mut(&workflow_id) {
                        match result {
                            Ok(_) => {
                                entry.status = "completed".into();
                                entry.finished_at = Some(finished_at);
                            }
                            Err(e) => {
                                entry.status = "failed".into();
                                entry.error = Some(format!("{e:?}"));
                                entry.finished_at = Some(finished_at);
                            }
                        }
                    }
                });

                Ok(format!(
                    "workflow_id={workflow_id} name={name} status=running"
                ))
            }
            WorkflowToolKind::Status => {
                let id_str = arguments
                    .first()
                    .map(|s| s.trim())
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "workflow_status: workflow_id gerekli".to_string())?;
                let uuid = Uuid::parse_str(id_str)
                    .map_err(|_| format!("Geçersiz workflow_id: {id_str}"))?;
                let entry = self
                    .registry
                    .get(&uuid)
                    .ok_or_else(|| format!("Workflow bulunamadı: {id_str}"))?;
                Ok(format!(
                    "workflow_id={} name={} status={} error={} started_at_ms={} finished_at_ms={}",
                    entry.workflow_id,
                    entry.name,
                    entry.status,
                    entry.error.as_deref().unwrap_or(""),
                    entry.started_at.timestamp_millis(),
                    entry.finished_at.map(|t| t.timestamp_millis()).unwrap_or(0)
                ))
            }
            WorkflowToolKind::List => {
                let limit: usize = arguments
                    .first()
                    .and_then(|s| s.parse().ok())
                    .filter(|&n| n > 0)
                    .unwrap_or(20)
                    .min(200);
                let mut list: Vec<_> = self
                    .registry
                    .iter()
                    .map(|e| {
                        (
                            e.started_at.timestamp_millis(),
                            format!(
                                "workflow_id={} name={} status={}",
                                e.workflow_id, e.name, e.status
                            ),
                        )
                    })
                    .collect();
                list.sort_by_key(|(ts, _)| std::cmp::Reverse(*ts));
                let lines: Vec<_> = list.into_iter().take(limit).map(|(_, s)| s).collect();
                Ok(if lines.is_empty() {
                    "[]".into()
                } else {
                    lines.join("\n")
                })
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn metadata() {
        assert_eq!(WorkflowToolKind::Start.tool_name(), "workflow_start");
        assert_eq!(WorkflowToolKind::Start.risk_level(), RiskLevel::High);
        assert_eq!(WorkflowToolKind::List.risk_level(), RiskLevel::Low);
    }

    #[test]
    fn step_json_parses() {
        let json = r#"[{"id":"s1","name":"run","type":"wasm","entrypoint":"main"}]"#;
        let steps: Vec<StepArg> = serde_json::from_str(json).unwrap();
        assert_eq!(steps.len(), 1);
        assert_eq!(steps[0].kind, "wasm");
    }
}
