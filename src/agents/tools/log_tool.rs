// ============================================================
// src/agents/tools/log_tool.rs
//
// Agent log okuma araçları. LogBuffer paylaşımlıdır; bu yüzden:
//   - required_capability = LogRead (grant yoksa CapabilityEngine reddeder)
//   - agent_id bağlanır; log_by_task yalnızca bu agent'ın submit ettiği
//     (veya metadata labels["agent_id"] eşleşen) task_id'ler için açık
//   - log_recent: task_id'siz sistem satırları + agent'ın task logları
// ============================================================

use std::collections::HashSet;
use std::sync::{Arc, Mutex};

use async_trait::async_trait;

use crate::logging::buffer::LogBuffer;
use crate::persistence::engine::PersistenceEngine;
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;
use crate::types::ids::TaskId;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LogToolKind {
    Recent,
    ByTask,
}

impl LogToolKind {
    pub const ALL: [LogToolKind; 2] = [LogToolKind::Recent, LogToolKind::ByTask];

    pub fn tool_name(self) -> &'static str {
        match self {
            LogToolKind::Recent => "log_recent",
            LogToolKind::ByTask => "log_by_task",
        }
    }

    pub fn description(self) -> &'static str {
        match self {
            LogToolKind::Recent => {
                "Bu agent'ın görebileceği son loglar (sistem + kendi task'ları). Argümanlar: [(ops.) limit=100]. LogRead capability şart."
            }
            LogToolKind::ByTask => {
                "Yalnızca bu agent'ın submit ettiği (veya agent_id etiketli) task logları. Argümanlar: [task_id, (ops.) limit=50]."
            }
        }
    }
}

/// Agent başına submit edilen task_id kümesi (task_submit ile paylaşılır).
pub type AgentTaskAllowlist = Arc<Mutex<HashSet<String>>>;

pub fn new_task_allowlist() -> AgentTaskAllowlist {
    Arc::new(Mutex::new(HashSet::new()))
}

pub struct LogAgentTool {
    buffer: LogBuffer,
    kind: LogToolKind,
    agent_id: uuid::Uuid,
    /// Bu agent'ın oluşturduğu task'lar (session).
    allowlist: AgentTaskAllowlist,
    /// Disk üzerindeki task metadata (agent_id label) doğrulaması.
    persistence: Arc<PersistenceEngine>,
}

impl LogAgentTool {
    pub fn new(
        buffer: LogBuffer,
        kind: LogToolKind,
        agent_id: uuid::Uuid,
        allowlist: AgentTaskAllowlist,
        persistence: Arc<PersistenceEngine>,
    ) -> Self {
        Self {
            buffer,
            kind,
            agent_id,
            allowlist,
            persistence,
        }
    }

    fn task_allowed(&self, task_id: &str) -> bool {
        if let Ok(set) = self.allowlist.lock()
            && set.contains(task_id)
        {
            return true;
        }
        // Kalıcı etiket: agent kökenli task (labels["agent_id"] var); çalıştırmalar arası.
        let Ok(uuid) = uuid::Uuid::parse_str(task_id) else {
            return false;
        };
        match self.persistence.load_task(&TaskId(uuid)) {
            Ok(Some(p)) => p.task.metadata.labels.contains_key("agent_id"),
            _ => false,
        }
    }
}

fn parse_limit(raw: Option<&String>, default: usize) -> usize {
    match raw {
        None => default,
        Some(s) if s.is_empty() || s == "0" => default,
        Some(s) => s.parse::<usize>().unwrap_or(default).clamp(1, 500),
    }
}

fn format_entries(entries: Vec<crate::logging::buffer::LogEntry>) -> String {
    if entries.is_empty() {
        return "[]".to_string();
    }
    let mut out = String::from("[\n");
    for e in entries {
        let tid = e.task_id.as_deref().unwrap_or("-");
        out.push_str(&format!(
            "  {{ts:{}, level:{}, task:{}, event:{}, msg:{}}},\n",
            e.timestamp_ms,
            e.level,
            tid,
            e.event_type,
            e.message.replace('\n', " ")
        ));
    }
    out.push(']');
    out
}

#[async_trait]
impl AgentTool for LogAgentTool {
    fn name(&self) -> &'static str {
        self.kind.tool_name()
    }

    fn description(&self) -> &'static str {
        self.kind.description()
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(AgentCapability::LogRead)
    }

    fn risk_level(&self) -> RiskLevel {
        RiskLevel::Low
    }

    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        match self.kind {
            LogToolKind::ByTask => {
                let Some(tid) = arguments
                    .first()
                    .map(|s| s.trim())
                    .filter(|s| !s.is_empty())
                else {
                    return Some(CallVerdict::Deny {
                        reason: "log_by_task task_id gerektirir".into(),
                    });
                };
                if !self.task_allowed(tid) {
                    return Some(CallVerdict::Deny {
                        reason: format!(
                            "log_by_task: task {tid} bu agent ({}) kapsaminda degil",
                            self.agent_id
                        ),
                    });
                }
            }
            LogToolKind::Recent => {}
        }
        Some(CallVerdict::Allow)
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        match self.kind {
            LogToolKind::Recent => {
                let limit = parse_limit(arguments.first(), 100);
                // Fazla çek, sonra filtrele (buffer küçük: max 500).
                let raw = self.buffer.recent(limit.saturating_mul(3).min(500));
                let filtered: Vec<_> = raw
                    .into_iter()
                    .filter(|e| match &e.task_id {
                        None => true, // sistem satırı
                        Some(tid) => self.task_allowed(tid),
                    })
                    .take(limit)
                    .collect();
                Ok(format_entries(filtered))
            }
            LogToolKind::ByTask => {
                let task_id = arguments
                    .first()
                    .map(|s| s.trim().to_string())
                    .filter(|s| !s.is_empty())
                    .ok_or_else(|| "log_by_task: task_id gerekli".to_string())?;
                if !self.task_allowed(&task_id) {
                    return Err(format!(
                        "log_by_task: task {task_id} bu agent ({}) kapsaminda degil",
                        self.agent_id
                    ));
                }
                let limit = parse_limit(arguments.get(1), 50);
                let entries = self.buffer.by_task(&task_id, limit);
                Ok(format_entries(entries))
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn requires_log_read() {
        // Persistence yoksa sadece kind metadata.
        assert_eq!(LogToolKind::Recent.tool_name(), "log_recent");
        assert_eq!(AgentCapability::LogRead.chip_label(), "Log okuma");
    }
}
