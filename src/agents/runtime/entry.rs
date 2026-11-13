use std::sync::Arc;

use tracing::info;

use crate::agents::approval::{ApprovalStore, PendingApproval};
use crate::agents::budget::{AgentExecutionBudget, BudgetAccounting};
use crate::agents::cancellation::CancellationToken;
use crate::agents::context::AgentContext;
use crate::agents::observability::{AgentEvent, AgentEventKind, AgentEventSink};
use crate::agents::planner::StepRecord;
use crate::agents::reasoning::{ReasoningPhase, ReasoningTrace};
use crate::agents::state::AgentState;
use crate::agents::tools::AgentTool;
use crate::ai::routing::router::ProviderRouter;
use crate::errors::runtime::RuntimeError;
use crate::logging::audit::{AuditEventKind, AuditLog, summarize_output};
use crate::security::capability_engine::CapabilityEngine;
use crate::security::governor::GovernorDecision;
use crate::security::risk_engine::RiskEngine;

use super::{AgentOutcome, AgentRuntime, now_ms};

impl AgentRuntime {
    /// Agent execution döngüsü.
    ///
    /// objective → plan → adım adım çalıştır → AgentOutcome
    ///
    /// `ai_router`: kullanıcının Ayarlar'da aktif ettiği AI provider'a
    /// erişim sağlar (None ise plan üretimi fallback_plan'a düşer —
    /// runtime hiç donmaz).
    /// Yeni kod için mümkünse `AgentRuntimeConfig` + `from_config` kullanın.
    #[allow(clippy::too_many_arguments)]
    pub async fn execute(
        context: AgentContext,
        objective: String,
        budget: AgentExecutionBudget,
        tools: Vec<Arc<dyn AgentTool>>,
        ai_router: Option<Arc<ProviderRouter>>,
        capability_engine: Option<Arc<CapabilityEngine>>,
        risk_engine: Option<Arc<RiskEngine>>,
        approval_store: Option<Arc<ApprovalStore>>,
        audit_log: Option<Arc<AuditLog>>,
    ) -> Result<AgentOutcome, RuntimeError> {
        info!(
            agent_id = %context.agent_id,
            execution_id = %context.execution_id,
            objective = %objective,
            "Agent execution started"
        );

        let mut runtime = Self::new(
            budget,
            tools,
            ai_router,
            capability_engine,
            risk_engine,
            approval_store,
            audit_log,
        );
        // B10: üretim giriş noktası — eksik motor "izin ver" demek değildir.
        runtime.governor.set_fail_closed(true);
        runtime.begin_execution(&context, &objective);
        let result = runtime.run(context.clone(), objective).await;
        runtime.finish_execution(&context, &result);
        result
    }

    /// Cancel token + event sink ile execution (kurumsal hostlar).
    #[allow(clippy::too_many_arguments)]
    pub async fn execute_with_control(
        context: AgentContext,
        objective: String,
        budget: AgentExecutionBudget,
        tools: Vec<Arc<dyn AgentTool>>,
        ai_router: Option<Arc<ProviderRouter>>,
        capability_engine: Option<Arc<CapabilityEngine>>,
        risk_engine: Option<Arc<RiskEngine>>,
        approval_store: Option<Arc<ApprovalStore>>,
        audit_log: Option<Arc<AuditLog>>,
        cancellation: CancellationToken,
        event_sink: Option<Arc<dyn AgentEventSink>>,
    ) -> Result<AgentOutcome, RuntimeError> {
        info!(
            agent_id = %context.agent_id,
            execution_id = %context.execution_id,
            objective = %objective,
            "Agent execution started (controlled)"
        );
        let mut runtime = Self::new_with_control(
            budget,
            tools,
            ai_router,
            capability_engine,
            risk_engine,
            approval_store,
            audit_log,
            cancellation,
            event_sink,
        );
        runtime.governor.set_fail_closed(true);
        runtime.begin_execution(&context, &objective);
        let result = runtime.run(context.clone(), objective).await;
        runtime.finish_execution(&context, &result);
        result
    }

    fn begin_execution(&mut self, context: &AgentContext, objective: &str) {
        self.accounting = BudgetAccounting::start(now_ms());
        self.emit(context, AgentEventKind::ExecutionStarted);
        self.transition(context, AgentState::Initializing, None);
        self.transition(
            context,
            AgentState::Planning,
            Some("objective received".into()),
        );
        self.reasoning_log.push(ReasoningTrace::new(
            context.agent_id.to_string(),
            ReasoningPhase::Plan,
            format!("objective: {objective}"),
        ));
        // AuditEventKind has no ExecutionStarted — host audit covers start via other events.
    }

    fn finish_execution(
        &mut self,
        context: &AgentContext,
        result: &Result<AgentOutcome, RuntimeError>,
    ) {
        match result {
            Ok(AgentOutcome::Completed) => {
                self.transition(context, AgentState::Completed, None);
                self.emit(context, AgentEventKind::ExecutionCompleted);
            }
            Ok(AgentOutcome::PendingApproval { approval_id }) => {
                self.transition(
                    context,
                    AgentState::Waiting,
                    Some(format!("approval {approval_id}")),
                );
                let mut ev = AgentEvent::new(
                    AgentEventKind::ApprovalRequested,
                    context.agent_id,
                    context.execution_id,
                );
                ev.message = Some(approval_id.to_string());
                self.emit_rich(ev);
            }
            Err(e) => {
                if self.cancellation.is_cancelled() {
                    self.lifecycle.force_terminal(
                        AgentState::Cancelled,
                        Some("cancelled".into()),
                        now_ms(),
                    );
                    self.emit(context, AgentEventKind::ExecutionCancelled);
                } else {
                    self.lifecycle.force_terminal(
                        AgentState::Failed,
                        Some(e.to_string()),
                        now_ms(),
                    );
                    self.emit(context, AgentEventKind::ExecutionFailed);
                }
            }
        }
    }

    /// V10 Sprint 5: onaylanmış bir PendingApproval'ı devam ettirir.
    ///
    /// Önce onay bekleyen tool_call'ı invoke eder — Governor'a TEKRAR
    /// sormadan, çünkü kullanıcı zaten açıkça onayladı (yeniden sorsak
    /// aynı RequiresApproval'ı alıp asla ilerleyemeyiz). Sonra
    /// `remaining_steps` ile normal döngüye devam eder.
    ///
    /// `tools`/`ai_router`/`capability_engine`/`risk_engine`/
    /// `approval_store`: resume anında çağıran tarafın (bridge) canlı
    /// runtime'ından TAZE olarak sağlanır — PendingApproval bunları
    /// saklamıyor (serialize edilemezler), sadece "kaldığı yer" bilgisini
    /// saklıyor.
    pub async fn resume(
        pending: PendingApproval,
        tools: Vec<Arc<dyn AgentTool>>,
        ai_router: Option<Arc<ProviderRouter>>,
        capability_engine: Option<Arc<CapabilityEngine>>,
        risk_engine: Option<Arc<RiskEngine>>,
        approval_store: Option<Arc<ApprovalStore>>,
        audit_log: Option<Arc<AuditLog>>,
    ) -> Result<AgentOutcome, RuntimeError> {
        info!(
            agent_id = %pending.context.agent_id,
            execution_id = %pending.context.execution_id,
            approval_id = %pending.id,
            "Resuming approved agent execution"
        );

        // Yeni kayıt: TOPLAM bütçe + duraklama anındaki sayaçlar; eski kayıt:
        // kalan bütçe (bkz. `ResumeSeed`).
        let seed = ResumeSeed::from_pending(&pending);
        let mut runtime = Self::new(
            AgentExecutionBudget {
                max_tokens: seed.budget_max_tokens,
                max_steps: seed.budget_max_steps,
                max_runtime_seconds: pending.budget.max_runtime_seconds,
            },
            tools,
            ai_router,
            capability_engine,
            risk_engine,
            approval_store,
            audit_log,
        );

        // B10: üretim giriş noktası — eksik motor "izin ver" demek değildir.
        runtime.governor.set_fail_closed(true);
        // Resume: onay sonrası süre sayacı bu noktadan başlar (onay
        // bekleme süresi runtime limitini yemez — bilinçli tasarım).
        runtime.accounting = BudgetAccounting::start(now_ms());
        // Resume control plane: yasal FSM zinciri.
        // Hata olursa warn + force terminal yerine soft devam (execution
        // yine de ilerler; state history tutarsız kalabilir).
        runtime.bootstrap_lifecycle_for_resume(&pending.context, pending.id);
        let mut ev = AgentEvent::new(
            AgentEventKind::ApprovalResolved,
            pending.context.agent_id,
            pending.context.execution_id,
        );
        ev.message = Some(pending.id.to_string());
        runtime.emit_rich(ev);

        runtime.audit(
            pending.context.agent_id,
            pending.context.execution_id,
            AuditEventKind::ExecutionResumed {
                approval_id: pending.id,
            },
        );

        // Onaylanan çağrıyı invoke et. Governor'ı TAMAMEN atlamıyoruz (B7):
        // kullanıcı onayı yalnızca "RequiresApproval"ı aşar; capability
        // reddi (grant sonradan geri alınmış olabilir) ve argüman
        // politikasının kesin reddi (Deny) onayla AŞILAMAZ.
        let tool = runtime
            .tools
            .iter()
            .find(|t| t.name() == pending.tool_call.tool_name)
            .cloned();

        let result = match tool {
            Some(tool) => match runtime.governor.evaluate_call(
                pending.context.agent_id,
                &tool,
                &pending.tool_call.arguments,
            ) {
                GovernorDecision::Deny { reason } => Err(format!(
                    "onaylanan çağrı artık reddediliyor (capability/politika): {reason}"
                )),
                // Allow veya RequiresApproval → kullanıcı zaten onayladı.
                _ => tool.invoke(pending.tool_call.arguments.clone()).await,
            },
            None => Err(format!(
                "onaylanan tool artık mevcut değil: '{}'",
                pending.tool_call.tool_name
            )),
        };

        let approved_output: String;
        let approved_success: bool;
        match result {
            Ok(output) => {
                runtime.audit(
                    pending.context.agent_id,
                    pending.context.execution_id,
                    AuditEventKind::ToolInvoked {
                        tool_name: pending.tool_call.tool_name.clone(),
                        success: true,
                        error: None,
                        arguments: pending.tool_call.arguments.clone(),
                        output: Some(summarize_output(&output)),
                    },
                );
                approved_output = output.clone();
                approved_success = true;
                runtime
                    .memory
                    .store(pending.id.to_string(), serde_json::Value::String(output));
            }
            Err(e) => {
                runtime.audit(
                    pending.context.agent_id,
                    pending.context.execution_id,
                    AuditEventKind::ToolInvoked {
                        tool_name: pending.tool_call.tool_name.clone(),
                        success: false,
                        error: Some(e.clone()),
                        arguments: pending.tool_call.arguments.clone(),
                        output: None,
                    },
                );
                // Otonom döngüde onaysız bir adım başarısız olduğunda hata
                // planlayıcıya geri verilir ve döngü sürer (bkz. loops.rs).
                // Onaylı adım da aynı şekilde davranmalı: aksi halde tek bir
                // yanlış yol/komut ("rm t.txt" → dosya yok) mesajdaki diğer
                // bağımsız işleri (ör. "k.txt yaz") de öldürür. Aynı çağrı
                // iki kez başarısız olursa döngü zaten durdurulur.
                if pending.autonomous && runtime.ai_router.is_some() {
                    approved_output = e;
                    approved_success = false;
                } else {
                    let message = format!("Onaylanan tool call başarısız oldu: {e}");
                    runtime.audit(
                        pending.context.agent_id,
                        pending.context.execution_id,
                        AuditEventKind::ExecutionFailed {
                            error: message.clone(),
                        },
                    );
                    let failed: Result<AgentOutcome, RuntimeError> =
                        Err(RuntimeError::TaskExecutionFailed { message });
                    runtime.finish_execution(&pending.context, &failed);
                    return failed;
                }
            }
        }

        // B6: duraklayan execution OTONOM döngüdeyse, onaylanan adım geçmişe
        // eklenir ve planlayıcıyla DEVAM edilir (eskiden onaylanan adımdan
        // sonra execution orada bitiyordu).
        if pending.autonomous
            && let Some(router) = runtime.ai_router.clone()
        {
            let mut history: Vec<StepRecord> =
                pending.history.iter().map(StepRecord::from).collect();
            let tokens = super::charged_tokens(&approved_output);
            history.push(StepRecord {
                step_name: if approved_success {
                    format!("{} (onaylandı)", pending.tool_call.tool_name)
                } else {
                    format!("{} (onaylandı, başarısız)", pending.tool_call.tool_name)
                },
                success: approved_success,
                output: approved_output,
                tool_call: Some(pending.tool_call.clone()),
            });
            let result = runtime
                .run_autonomous_steps(
                    &pending.context,
                    &pending.objective,
                    router,
                    history,
                    seed.steps,
                    seed.tokens.saturating_add(tokens),
                )
                .await;
            runtime.finish_execution(&pending.context, &result);
            return result;
        }

        // Eski kayıtta sayaçlar 0'dan başlar (budget zaten "kalan"); yeni kayıtta
        // toplam bütçeye karşı, onaylanan adım dahil sayılır.
        let (fixed_steps, fixed_tokens) = if seed.carries_total {
            let charged = if approved_success {
                super::charged_tokens(&approved_output)
            } else {
                0
            };
            (seed.steps, seed.tokens.saturating_add(charged))
        } else {
            (0, 0)
        };
        let result = runtime
            .run_steps(
                &pending.context,
                &pending.remaining_steps,
                fixed_steps,
                fixed_tokens,
                &pending.objective,
            )
            .await;
        runtime.finish_execution(&pending.context, &result);
        result
    }
}

/// Onaydan sonra devam eden koşunun bütçesi ve başlangıç sayaçları.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(super) struct ResumeSeed {
    /// Koşunun bütçesi. Yeni kayıtlarda TOPLAM bütçe; eski kayıtlarda kalan.
    pub(super) budget_max_tokens: usize,
    pub(super) budget_max_steps: usize,
    /// Onaylanan adım dahil, o ana kadar harcanan adım.
    pub(super) steps: usize,
    /// Onaylanan adımın çıktısı hariç, o ana kadar harcanan token.
    pub(super) tokens: usize,
    /// true: kayıt toplam bütçe taşıyor (yeni biçim).
    pub(super) carries_total: bool,
}

impl ResumeSeed {
    /// Eski kayıt (`budget_total` yok): kalan bütçe + sayaçlar bu noktadan başlar
    /// (adım 1). Yeni kayıt: toplam bütçe + duraklama anındaki sayaçlar.
    pub(super) fn from_pending(p: &PendingApproval) -> Self {
        match &p.budget_total {
            Some(total) => Self {
                budget_max_tokens: total.max_tokens,
                budget_max_steps: total.max_steps,
                steps: p.steps_used.saturating_add(1),
                tokens: p.tokens_used,
                carries_total: true,
            },
            None => Self {
                budget_max_tokens: p.budget.max_tokens,
                budget_max_steps: p.budget.max_steps,
                steps: 1,
                tokens: 0,
                carries_total: false,
            },
        }
    }
}

#[cfg(test)]
mod resume_seed_tests {
    use super::*;
    use crate::agents::context::AgentContext;
    use crate::agents::plans::ToolCall;
    use uuid::Uuid;

    fn pending(total: Option<AgentExecutionBudget>, used: (usize, usize)) -> PendingApproval {
        PendingApproval {
            id: Uuid::new_v4(),
            context: AgentContext {
                agent_id: Uuid::new_v4(),
                execution_id: Uuid::new_v4(),
                workflow_id: None,
            },
            objective: "o".into(),
            tool_call: ToolCall {
                tool_name: "t".into(),
                arguments: vec![],
            },
            reason: "r".into(),
            remaining_steps: vec![],
            // kalan = toplam − harcanan (10−4, 4096−1420)
            budget: AgentExecutionBudget {
                max_tokens: 2676,
                max_steps: 6,
                max_runtime_seconds: 600,
            },
            budget_total: total,
            steps_used: used.0,
            tokens_used: used.1,
            created_at: chrono::Utc::now(),
            autonomous: true,
            history: vec![],
            risk: None,
        }
    }

    #[test]
    fn new_records_resume_with_the_total_budget_and_carried_counters() {
        let total = AgentExecutionBudget {
            max_tokens: 4096,
            max_steps: 10,
            max_runtime_seconds: 600,
        };
        let seed = ResumeSeed::from_pending(&pending(Some(total), (4, 1420)));
        assert_eq!((seed.budget_max_steps, seed.budget_max_tokens), (10, 4096));
        // 4 harcanan + onaylanan adım
        assert_eq!((seed.steps, seed.tokens), (5, 1420));
        assert!(seed.carries_total);
    }

    #[test]
    fn old_records_keep_the_legacy_behaviour() {
        let seed = ResumeSeed::from_pending(&pending(None, (0, 0)));
        assert_eq!((seed.budget_max_steps, seed.budget_max_tokens), (6, 2676));
        assert_eq!((seed.steps, seed.tokens), (1, 0));
        assert!(!seed.carries_total);
    }
}
