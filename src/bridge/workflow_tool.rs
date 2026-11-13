// ============================================================
// src/bridge/workflow_tool.rs
//
// Agent'ın workflow başlatıp izleyebilmesi için araçlar (Faz 2b).
//
// `workflow_execution` capability'si şimdiye dek hiçbir araç tarafından
// istenmiyordu; bu dosya ona gerçek bir araç verir. Karar hattı değişmez:
//   capability (WorkflowExecution) → risk (High) → insan onayı → audit.
//
// Bilerek `bridge/` içinde (api/ DEĞİL): FRB yalnızca `bridge::api`'yi
// tarar, bu araçlar Dart'a sızmaz. Mevcut `start_workflow` /
// `get_workflow_status` mantığını yeniden kullanır; ikinci bir yürütme yolu yok.
// ============================================================

use std::sync::Arc;

use async_trait::async_trait;

use crate::api::rest::router::WorkflowStepRequest;
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;

/// Tek çağrıda başlatılabilecek en fazla adım (kontrolsüz büyük graf engeli).
const MAX_STEPS: usize = 50;
const MAX_NAME_CHARS: usize = 100;

/// `[ad, adımlar_json]` argümanlarını doğrular ve çözer.
fn parse_run_args(arguments: &[String]) -> Result<(String, Vec<WorkflowStepRequest>), String> {
    let name = arguments
        .first()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .ok_or_else(|| "workflow_run: eksik argüman `ad`".to_string())?;
    if name.chars().count() > MAX_NAME_CHARS {
        return Err(format!(
            "workflow_run: ad en fazla {MAX_NAME_CHARS} karakter olabilir"
        ));
    }
    let raw = arguments
        .get(1)
        .ok_or_else(|| "workflow_run: eksik argüman `adimlar_json`".to_string())?;
    let steps: Vec<WorkflowStepRequest> = serde_json::from_str(raw)
        .map_err(|e| format!("workflow_run: adimlar_json geçersiz: {e}"))?;
    if steps.is_empty() {
        return Err("workflow_run: en az bir adım gerekli".into());
    }
    if steps.len() > MAX_STEPS {
        return Err(format!(
            "workflow_run: en fazla {MAX_STEPS} adım desteklenir (verilen: {})",
            steps.len()
        ));
    }
    Ok((name, steps))
}

/// Workflow başlatır; hemen döner (yürütme arka planda).
pub(crate) struct WorkflowRunTool;

#[async_trait]
impl AgentTool for WorkflowRunTool {
    fn name(&self) -> &'static str {
        "workflow_run"
    }

    fn description(&self) -> &'static str {
        "Workflow başlatır ve HEMEN döner; sonucu workflow_status ile sorgula. \
         Argümanlar: [ad, adimlar_json]. adimlar_json bir JSON dizisidir; her adım: \
         {\"id\":\"a\",\"name\":\"Adım\",\"type\":\"wasm\",\"entrypoint\":\"<64-hex-hash>#export\",\
         \"depends_on\":[\"önceki_id\"],\"retryable\":false}. Her çağrı insan onayı ister."
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(AgentCapability::WorkflowExecution)
    }

    fn risk_level(&self) -> RiskLevel {
        RiskLevel::High
    }

    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        Some(match parse_run_args(arguments) {
            Err(reason) => CallVerdict::Deny { reason },
            Ok((name, steps)) => CallVerdict::Ask {
                reason: format!(
                    "'{name}' workflow'u {} adımla başlatılacak; onay gerekli",
                    steps.len()
                ),
            },
        })
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        // Doğrulama runtime'a dokunmadan ÖNCE (TOCTOU: onaydan sonra da denetlenir).
        let (name, steps) = parse_run_args(&arguments)?;
        let started = crate::bridge::api::workflow::start_workflow(name, steps).await?;
        Ok(format!(
            "workflow başlatıldı: workflow_id={} ad={} durum={}",
            started.workflow_id, started.name, started.status
        ))
    }
}

/// Workflow durumunu okur (salt okunur).
pub(crate) struct WorkflowStatusTool;

#[async_trait]
impl AgentTool for WorkflowStatusTool {
    fn name(&self) -> &'static str {
        "workflow_status"
    }

    fn description(&self) -> &'static str {
        "Workflow durumunu sorgular (running | completed | failed). Argümanlar: [workflow_id]."
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(AgentCapability::WorkflowExecution)
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        let id = arguments
            .first()
            .map(|s| s.trim().to_string())
            .filter(|s| !s.is_empty())
            .ok_or_else(|| "workflow_status: eksik argüman `workflow_id`".to_string())?;
        let st = crate::bridge::api::workflow::get_workflow_status(id)?;
        Ok(match st.error {
            Some(err) => format!("durum={} ad={} hata={err}", st.status, st.name),
            None => format!("durum={} ad={}", st.status, st.name),
        })
    }
}

/// Workflow araçlarını agent'ın araç listesine ekler. Listede olmak izin
/// vermez: `workflow_execution` yetkisi + Governor/onay zinciri şarttır.
pub(crate) fn append_workflow_tools(tools: &mut Vec<Arc<dyn AgentTool>>) {
    tools.push(Arc::new(WorkflowRunTool));
    tools.push(Arc::new(WorkflowStatusTool));
}

#[cfg(test)]
mod tests {
    use super::*;

    fn a(items: &[&str]) -> Vec<String> {
        items.iter().map(|s| s.to_string()).collect()
    }

    const ONE_STEP: &str = r#"[{"id":"a","name":"A","type":"wasm","entrypoint":"x"}]"#;

    #[test]
    fn run_requires_workflow_capability_and_high_risk() {
        let t = WorkflowRunTool;
        assert_eq!(
            t.required_capability(),
            Some(AgentCapability::WorkflowExecution)
        );
        assert_eq!(t.risk_level(), RiskLevel::High);
        assert!(t.description().contains("Argüman"));
        let s = WorkflowStatusTool;
        assert_eq!(s.risk_level(), RiskLevel::Low);
        assert_eq!(
            s.required_capability(),
            Some(AgentCapability::WorkflowExecution)
        );
    }

    #[test]
    fn valid_run_always_asks_and_bad_input_is_denied() {
        let t = WorkflowRunTool;
        assert!(matches!(
            t.assess_call(&a(&["yedekle", ONE_STEP])),
            Some(CallVerdict::Ask { .. })
        ));
        for bad in [
            a(&[]),
            a(&["ad"]),
            a(&["", ONE_STEP]),
            a(&["ad", "bu json değil"]),
            a(&["ad", "[]"]),
        ] {
            assert!(
                matches!(t.assess_call(&bad), Some(CallVerdict::Deny { .. })),
                "{bad:?} reddedilmeliydi"
            );
        }
    }

    #[test]
    fn too_many_steps_are_rejected() {
        let step = r#"{"id":"a","name":"A","type":"wasm"}"#;
        let many = format!("[{}]", vec![step; MAX_STEPS + 1].join(","));
        assert!(parse_run_args(&a(&["ad", &many])).is_err());
        let ok = format!("[{}]", vec![step; MAX_STEPS].join(","));
        assert!(parse_run_args(&a(&["ad", &ok])).is_ok());
    }

    #[tokio::test]
    async fn invalid_input_fails_before_the_runtime_is_touched() {
        let err = WorkflowRunTool
            .invoke(a(&["ad", "bozuk"]))
            .await
            .unwrap_err();
        assert!(err.contains("geçersiz"), "{err}");
        assert!(WorkflowStatusTool.invoke(vec![]).await.is_err());
    }

    #[test]
    fn append_registers_both_tools() {
        let mut tools: Vec<Arc<dyn AgentTool>> = Vec::new();
        append_workflow_tools(&mut tools);
        let names: Vec<_> = tools.iter().map(|t| t.name()).collect();
        assert_eq!(names, ["workflow_run", "workflow_status"]);
    }
}
