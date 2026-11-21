// ============================================================
// src/agents/tools/remote_tool.rs
//
// Remote / cluster AgentTool adaptörleri.
// - cluster_status: mevcut ClusterState okuma
// - remote_execute_task: sağlıklı node seçip RemoteCommand::ExecuteTask
//   gönderir (HttpTransport — mevcut protocol)
// ============================================================

use std::sync::Arc;

use async_trait::async_trait;
use uuid::Uuid;

use crate::remote::cluster::ClusterState;
use crate::remote::protocol::RemoteCommand;
use crate::remote::transport::HttpTransport;
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RemoteToolKind {
    ClusterStatus,
    /// Sağlıklı bir node'a ExecuteTask komutu gönder.
    ExecuteTask,
}

impl RemoteToolKind {
    pub const ALL: [RemoteToolKind; 2] =
        [RemoteToolKind::ClusterStatus, RemoteToolKind::ExecuteTask];

    pub fn tool_name(self) -> &'static str {
        match self {
            RemoteToolKind::ClusterStatus => "cluster_status",
            RemoteToolKind::ExecuteTask => "remote_execute_task",
        }
    }

    pub fn description(self) -> &'static str {
        match self {
            RemoteToolKind::ClusterStatus => "Cluster durumu ve node listesi. Argümanlar: yok.",
            RemoteToolKind::ExecuteTask => {
                "Uzak node'a ExecuteTask HTTP komutu gönder (yalnızca teslim; uzak tamamlanma garantisi YOK). Argümanlar: [task_id, (ops.) node_id]. MEKANZEKA_CLUSTER_TOKEN her iki uçta zorunlu."
            }
        }
    }

    pub fn risk_level(self) -> RiskLevel {
        match self {
            RemoteToolKind::ClusterStatus => RiskLevel::Low,
            RemoteToolKind::ExecuteTask => RiskLevel::High,
        }
    }
}

/// `MEKANZEKA_CLUSTER_TOKEN` ayarlı mı (boş değer = ayarsız).
fn cluster_token_set() -> bool {
    std::env::var("MEKANZEKA_CLUSTER_TOKEN")
        .map(|s| !s.is_empty())
        .unwrap_or(false)
}

/// `remote_execute_task` karar mantığı (saf: ortama dokunmaz → testte set_var gerekmez).
fn assess_execute(arguments: &[String], token_set: bool) -> CallVerdict {
    if arguments
        .first()
        .map(|s| s.trim().is_empty())
        .unwrap_or(true)
    {
        return CallVerdict::Deny {
            reason: "remote_execute_task: task_id gerekli".into(),
        };
    }
    // Token yoksa agent onayla bile güvenli remote sınırını kanıtlayamaz.
    if !token_set {
        return CallVerdict::Deny {
            reason: "remote_execute_task: MEKANZEKA_CLUSTER_TOKEN ayarlı değil — uzak uç kimlik doğrulamasız kalabilir; fail-closed".into(),
        };
    }
    CallVerdict::Ask {
        reason: "uzak HTTP komut teslimi yüksek risk — tamamlanma değil, yalnızca delivery; onay gerekli".into(),
    }
}

pub struct RemoteAgentTool {
    cluster: Arc<ClusterState>,
    kind: RemoteToolKind,
}

impl RemoteAgentTool {
    pub fn new(cluster: Arc<ClusterState>, kind: RemoteToolKind) -> Self {
        Self { cluster, kind }
    }
}

#[async_trait]
impl AgentTool for RemoteAgentTool {
    fn name(&self) -> &'static str {
        self.kind.tool_name()
    }

    fn description(&self) -> &'static str {
        self.kind.description()
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(AgentCapability::RemoteExecution)
    }

    fn risk_level(&self) -> RiskLevel {
        self.kind.risk_level()
    }

    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        match self.kind {
            RemoteToolKind::ClusterStatus => Some(CallVerdict::Allow),
            RemoteToolKind::ExecuteTask => Some(assess_execute(arguments, cluster_token_set())),
        }
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        match self.kind {
            RemoteToolKind::ClusterStatus => {
                let nodes = self.cluster.nodes();
                let mut lines = Vec::new();
                lines.push(format!(
                    "health={:?} total={} healthy={} quorum={} leader={}",
                    self.cluster.health(),
                    self.cluster.size(),
                    self.cluster.healthy_count(),
                    self.cluster.has_quorum(),
                    self.cluster
                        .leader()
                        .map(|u| u.to_string())
                        .unwrap_or_else(|| "-".into())
                ));
                for n in nodes {
                    let hb = self.cluster.heartbeat(&n.node_id);
                    lines.push(format!(
                        "node_id={} addr={} healthy={} caps={:?} cpu={} mem_mb={} active={}",
                        n.node_id,
                        n.address,
                        n.healthy,
                        n.capabilities,
                        hb.as_ref().map(|h| h.cpu_usage_percent).unwrap_or(0.0),
                        hb.as_ref().map(|h| h.memory_usage_mb as u64).unwrap_or(0),
                        hb.as_ref().map(|h| h.active_executions as u64).unwrap_or(0),
                    ));
                }
                Ok(lines.join("\n"))
            }
            RemoteToolKind::ExecuteTask => {
                let task_id_str = arguments
                    .first()
                    .map(|s| s.trim())
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "remote_execute_task: task_id gerekli".to_string())?;
                let task_id = Uuid::parse_str(task_id_str)
                    .map_err(|_| format!("Geçersiz task_id: {task_id_str}"))?;

                let target_node = if let Some(nid) =
                    arguments.get(1).map(|s| s.trim()).filter(|s| !s.is_empty())
                {
                    let nid =
                        Uuid::parse_str(nid).map_err(|_| format!("Geçersiz node_id: {nid}"))?;
                    self.cluster
                        .nodes()
                        .into_iter()
                        .find(|n| n.node_id == nid)
                        .ok_or_else(|| format!("Node bulunamadı: {nid}"))?
                } else {
                    self.cluster
                        .nodes()
                        .into_iter()
                        .find(|n| n.healthy)
                        .ok_or_else(|| "Sağlıklı node yok".to_string())?
                };

                let transport = HttpTransport::new(self.cluster.clone());
                let cmd = RemoteCommand::ExecuteTask { task_id };
                // HTTP 2xx = paket karşı node'a ulaştı. Uzak yürütmenin
                // Completed/Failed olduğu bu API ile doğrulanmaz.
                let ok = transport.send_to(&target_node.address, &cmd).await;

                Ok(format!(
                    "command=ExecuteTask task_id={task_id} target_node={} address={} http_delivered={ok} remote_completion=unknown note=delivery_only_not_execution_result",
                    target_node.node_id, target_node.address
                ))
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn metadata() {
        assert_eq!(RemoteToolKind::ClusterStatus.tool_name(), "cluster_status");
        assert_eq!(RemoteToolKind::ExecuteTask.risk_level(), RiskLevel::High);
    }

    #[test]
    fn execute_requires_task_id() {
        assert!(matches!(
            assess_execute(&[], true),
            CallVerdict::Deny { .. }
        ));
        assert!(matches!(
            assess_execute(&["  ".into()], true),
            CallVerdict::Deny { .. }
        ));
    }

    #[test]
    fn execute_fails_closed_without_token() {
        let args = [Uuid::new_v4().to_string()];
        assert!(matches!(
            assess_execute(&args, false),
            CallVerdict::Deny { .. }
        ));
    }

    #[test]
    fn execute_asks_when_token_present() {
        let args = [Uuid::new_v4().to_string()];
        assert!(matches!(
            assess_execute(&args, true),
            CallVerdict::Ask { .. }
        ));
    }

    #[test]
    fn cluster_status_is_allowed() {
        let tool =
            RemoteAgentTool::new(Arc::new(ClusterState::new()), RemoteToolKind::ClusterStatus);
        assert!(matches!(tool.assess_call(&[]), Some(CallVerdict::Allow)));
    }
}
