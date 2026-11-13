//! Agent runtime — plan → guard → invoke → memory döngüsü.
//!
//! Alt modüller:
//! - [`outcome`] — AgentOutcome / StepOutcome
//! - [`control`] — cancel, budget, lifecycle, events
//! - [`entry`] — execute / resume giriş noktaları
//! - [`loops`] — sabit plan ve otonom döngüler
//! - [`step`] — guarded step + tool invoke

use std::sync::Arc;
use std::time::{SystemTime, UNIX_EPOCH};

use crate::agents::approval::ApprovalStore;
use crate::agents::budget::{AgentExecutionBudget, BudgetAccounting};
use crate::agents::cancellation::CancellationToken;
use crate::agents::lifecycle::AgentLifecycle;
use crate::agents::memory::AgentMemory;
use crate::agents::observability::AgentEventSink;
use crate::agents::reasoning::ReasoningLog;
use crate::agents::tools::AgentTool;
use crate::ai::routing::router::ProviderRouter;
use crate::logging::audit::AuditLog;
use crate::security::capability_engine::CapabilityEngine;
use crate::security::governor::SecurityGovernor;
use crate::security::risk_engine::RiskEngine;

pub mod control;
pub mod entry;
pub mod executor;
pub mod loops;
pub mod outcome;
pub mod step;

pub use outcome::AgentOutcome;
pub(crate) use outcome::StepOutcome;

pub use crate::security::governor::HighRiskPolicy;

// AgentRuntimeConfig is defined below and publicly usable.

/// Runtime kurulum parametreleri — çok argümanlı constructor'ları toplar.
#[derive(Clone)]
pub struct AgentRuntimeConfig {
    pub budget: AgentExecutionBudget,
    pub tools: Vec<Arc<dyn AgentTool>>,
    pub ai_router: Option<Arc<ProviderRouter>>,
    pub capability_engine: Option<Arc<CapabilityEngine>>,
    pub risk_engine: Option<Arc<RiskEngine>>,
    pub approval_store: Option<Arc<ApprovalStore>>,
    pub audit_log: Option<Arc<AuditLog>>,
    pub cancellation: CancellationToken,
    pub event_sink: Option<Arc<dyn AgentEventSink>>,
}

impl AgentRuntimeConfig {
    pub fn new(budget: AgentExecutionBudget, tools: Vec<Arc<dyn AgentTool>>) -> Self {
        Self {
            budget,
            tools,
            ai_router: None,
            capability_engine: None,
            risk_engine: None,
            approval_store: None,
            audit_log: None,
            cancellation: CancellationToken::new(),
            event_sink: None,
        }
    }

    pub fn with_ai_router(mut self, r: Arc<ProviderRouter>) -> Self {
        self.ai_router = Some(r);
        self
    }

    pub fn with_capability_engine(mut self, e: Arc<CapabilityEngine>) -> Self {
        self.capability_engine = Some(e);
        self
    }

    pub fn with_risk_engine(mut self, e: Arc<RiskEngine>) -> Self {
        self.risk_engine = Some(e);
        self
    }

    pub fn with_approval_store(mut self, s: Arc<ApprovalStore>) -> Self {
        self.approval_store = Some(s);
        self
    }

    pub fn with_audit_log(mut self, l: Arc<AuditLog>) -> Self {
        self.audit_log = Some(l);
        self
    }

    pub fn with_cancellation(mut self, c: CancellationToken) -> Self {
        self.cancellation = c;
        self
    }

    pub fn with_event_sink(mut self, s: Arc<dyn AgentEventSink>) -> Self {
        self.event_sink = Some(s);
        self
    }
}

pub struct AgentRuntime {
    memory: AgentMemory,
    tools: Vec<Arc<dyn AgentTool>>,
    budget: AgentExecutionBudget,
    ai_router: Option<Arc<ProviderRouter>>,
    /// Planlayıcıya yalnız agent'ın KULLANABİLECEĞİ araçları göstermek için
    /// (Governor'ın içindeki kopyaya erişilemez).
    capability_engine: Option<Arc<CapabilityEngine>>,
    /// V10 Sprint 4: Capability + Risk kararları artık tek bir
    /// SecurityGovernor üzerinden alınıyor — bkz. check_and_invoke.
    governor: SecurityGovernor,
    /// V10 Sprint 5: RequiresApproval durumunda duraklatma kaydının
    /// yazılacağı yer. None ise (eski/basit kullanım) execution yine
    /// duraklatılır ama kayıt hiçbir yerde saklanmaz — kullanıcı asla
    /// onaylayamaz, fiilen kalıcı ret gibi davranır.
    approval_store: Option<Arc<ApprovalStore>>,
    /// V10 Sprint 6: Governor kararlarının, tool çağrılarının ve
    /// pause/resume olaylarının yazıldığı denetim izi. None ise
    /// (eski/basit kullanım) hiçbir şey kaydedilmez — davranış
    /// değişmez, sadece iz kalmaz.
    audit_log: Option<Arc<AuditLog>>,
    /// Kurumsal kontrol düzlemi (opsiyonel — None ise davranış eski sürümle aynı).
    lifecycle: AgentLifecycle,
    cancellation: CancellationToken,
    event_sink: Option<Arc<dyn AgentEventSink>>,
    accounting: BudgetAccounting,
    reasoning_log: ReasoningLog,
}

impl AgentRuntime {
    /// Tercih edilen kurulum yolu — `AgentRuntimeConfig` builder ile.
    pub fn from_config(cfg: AgentRuntimeConfig) -> Self {
        let now = now_ms();
        Self {
            memory: AgentMemory::new(),
            tools: cfg.tools,
            budget: cfg.budget,
            ai_router: cfg.ai_router,
            capability_engine: cfg.capability_engine.clone(),
            governor: SecurityGovernor::new(cfg.capability_engine, cfg.risk_engine),
            approval_store: cfg.approval_store,
            audit_log: cfg.audit_log,
            lifecycle: AgentLifecycle::new(),
            cancellation: cfg.cancellation,
            event_sink: cfg.event_sink,
            accounting: BudgetAccounting::start(now),
            reasoning_log: ReasoningLog::default(),
        }
    }

    /// Geriye dönük uyumluluk — mümkünse `from_config` tercih edin.
    pub fn new(
        budget: AgentExecutionBudget,
        tools: Vec<Arc<dyn AgentTool>>,
        ai_router: Option<Arc<ProviderRouter>>,
        capability_engine: Option<Arc<CapabilityEngine>>,
        risk_engine: Option<Arc<RiskEngine>>,
        approval_store: Option<Arc<ApprovalStore>>,
        audit_log: Option<Arc<AuditLog>>,
    ) -> Self {
        Self::new_with_control(
            budget,
            tools,
            ai_router,
            capability_engine,
            risk_engine,
            approval_store,
            audit_log,
            CancellationToken::new(),
            None,
        )
    }

    /// Kontrol düzlemi ile oluştur (cancel token + event sink).
    /// Yeni kod için `AgentRuntimeConfig` + `from_config` kullanın.
    #[allow(clippy::too_many_arguments)]
    pub fn new_with_control(
        budget: AgentExecutionBudget,
        tools: Vec<Arc<dyn AgentTool>>,
        ai_router: Option<Arc<ProviderRouter>>,
        capability_engine: Option<Arc<CapabilityEngine>>,
        risk_engine: Option<Arc<RiskEngine>>,
        approval_store: Option<Arc<ApprovalStore>>,
        audit_log: Option<Arc<AuditLog>>,
        cancellation: CancellationToken,
        event_sink: Option<Arc<dyn AgentEventSink>>,
    ) -> Self {
        Self::from_config(AgentRuntimeConfig {
            budget,
            tools,
            ai_router,
            capability_engine,
            risk_engine,
            approval_store,
            audit_log,
            cancellation,
            event_sink,
        })
    }
}

pub(super) fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

/// Kabaca token tahmini (gerçek tokenizer yok).
/// Kelime sayısı ile ~4 karakter/token üst sınırının büyüğünü alır;
/// boş çıktıda 0 döner. Budget aşımını erken yakalamaya yardımcı olur.
pub(super) fn estimate_tokens(text: &str) -> usize {
    if text.is_empty() {
        return 0;
    }
    let by_words = text.split_whitespace().count();
    let by_chars = text.chars().count().div_ceil(4);
    by_words.max(by_chars)
}

/// Tek bir adımın çıktısı için bütçeye yazılabilecek en çok token.
///
/// Planlayıcı bir adımın çıktısından en çok son 12 000 karakteri görür
/// (`planner::HISTORY_LAST_OUTPUT_CHARS`, ≈3 000 token); görmediği kısmı bütçeden
/// düşmek, uzun bir CI günlüğü okuyan agent'ı tek adımda bitirirdi.
pub(super) const STEP_OUTPUT_TOKEN_CAP: usize = 3_000;

/// Bir adım çıktısının bütçeye yazılacak token tahmini (üst sınırlı).
pub(super) fn charged_tokens(output: &str) -> usize {
    estimate_tokens(output).min(STEP_OUTPUT_TOKEN_CAP)
}

#[cfg(test)]
mod charge_tests {
    use super::*;

    #[test]
    fn short_output_is_charged_in_full() {
        assert_eq!(charged_tokens(""), 0);
        assert_eq!(charged_tokens("bir iki üç"), estimate_tokens("bir iki üç"));
    }

    #[test]
    fn huge_output_is_capped_at_what_the_planner_can_see() {
        let log = "satır ".repeat(50_000);
        assert!(estimate_tokens(&log) > STEP_OUTPUT_TOKEN_CAP);
        assert_eq!(charged_tokens(&log), STEP_OUTPUT_TOKEN_CAP);
    }
}
