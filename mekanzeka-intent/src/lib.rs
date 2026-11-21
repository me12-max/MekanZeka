//! # mekanzeka-intent v0.4 — frozen architecture
//!
//! ```text
//! Natural Language
//!      → Intent Engine (heuristic | model | hybrid)
//!      → UserIntent → Ambiguity
//!      → Requirements (heuristic | model | hybrid)
//!      → Validation
//!      → Task Compilation (requirement_tasks → strategy.optimize → graph)
//!      → TaskGraph → CompiledTask
//!      → TaskLayerAdapter  →  existing Task Layer
//!      → Agent Planner / Runtime
//! ```
//!
//! Vendor LLM bağımlılığı yok: host `StructuredLlm` implement eder.

pub mod adapter;
pub mod ambiguity;
pub mod compilation;
pub mod constraint_check;
pub mod constraints;
pub mod context;
pub mod errors;
pub mod extraction;
pub mod feedback;
pub mod integration_contract;
pub mod intent;
pub mod pipeline;
pub mod provider;
pub mod requirement;
pub mod validation;
pub mod validation_outcome;

pub use adapter::{export_to_task_layer, IdentityTaskAdapter, TaskLayerAdapter};
pub use ambiguity::{
    analyze as analyze_ambiguity, analyze_with_context as analyze_ambiguity_with_context,
    AmbiguityLevel, AmbiguityReport, RecommendedAction,
};
pub use compilation::{
    expand_requirement_set, expand_requirement_set_with_depth, schedule_execution, CompileStrategy,
    CompiledTask, DependencyBlock, DependencyBlockKind, DependencyEdge, DependencyKind,
    ExecutionSchedule, PlanDepth, TaskGraph, TaskGraphCompiler, TaskNode, TaskPriority, TaskRole,
    TaskSpec, TaskStatus, TaskVerification,
};
pub use constraint_check::{
    evaluate_constraints, mandatory_constraints_satisfied, ConstraintCheckResult,
};
pub use constraints::Constraints;
pub use context::{ExtractionContext, ProjectContextSnapshot};
pub use errors::{IntentError, Result};
pub use extraction::{
    ExtractionPolicy, HeuristicExtractor, HybridExtractionResult, HybridIntentExtractor,
    IntentExtractor, ModelAttempt, ModelIntentExtractor,
};
pub use feedback::{
    apply_revision, propose_revision, ExecutionFeedback, FailureKind, RevisionProposal,
};
pub use intent::{
    fold_term_for_matching, normalize_for_matching, ConstraintKind, ConstraintPredicate,
    EvidenceOrigin, Intent, IntentAnalysis, IntentConstraint, IntentEvidence, IntentGoal,
    IntentKind, RiskLevel, UserIntent,
};
pub use pipeline::{
    AcceptanceCriterionTraceability, AcceptanceTraceabilityStatus, ConstraintTraceability,
    ExtractorSource, GoalTraceability, GoalTraceabilityStatus, IntentPipeline, PipelineResult,
    PlanConsistencyReport,
};
pub use provider::{
    parse_json, FailingLlm, StaticJsonLlm, StructuredLlm, StructuredRequest, StructuredResponse,
};
pub use requirement::{
    AcceptanceCriterion, Entity, FuncArea, FunctionalRequirement, HeuristicRequirementExtractor,
    HybridRequirementExtractor, ModelRequirementExtractor, NonFunctionalRequirement, Preferences,
    Priority, ProjectConstraint, QualityAttribute, RequirementExtractor, RequirementSet, Scope,
    TechChoice, Unknowns, VerificationMethod,
};
pub use validation::{
    note_evidence_reliability, validate_domains, validate_graph, validate_requirement_set,
    validate_requirement_set_for_risk, ValidationReport,
};

/// Validation execution records and completion assessment (no command execution).
pub use validation_outcome::{
    assess_plan_validation, CriterionValidationSummary, PlanValidationReport, PlanValidationStatus,
    ValidationAttempt, ValidationAttemptStatus, ValidationStatus,
};

/// Versioned DTO for handing an intent plan to a host application/runtime.
pub use integration_contract::{
    AcceptanceLinkStatus, AcceptanceTraceabilityContract, AmbiguityContract,
    ConstraintTraceabilityContract, ContractConstraint, ContractDependency, ContractDependencyKind,
    ContractTraceability, GoalCoverageStatus, GoalTraceabilityContract, IntentContractSummary,
    IntentPlanContract, PlanQualitySummary, RequirementContractSummary,
    INTENT_PLAN_CONTRACT_VERSION,
};

pub fn compile_intent(
    input: &str,
    constraints: Constraints,
) -> Result<(UserIntent, RequirementSet, TaskGraph, AmbiguityReport)> {
    let r = IntentPipeline::new(constraints).process(input)?;
    Ok((r.intent, r.requirements, r.graph, r.ambiguity))
}

pub fn compile_intent_with_context(
    input: &str,
    constraints: Constraints,
    ctx: &ProjectContextSnapshot,
) -> Result<(UserIntent, RequirementSet, TaskGraph, AmbiguityReport)> {
    let r = IntentPipeline::new(constraints).process_with_context(input, ctx)?;
    Ok((r.intent, r.requirements, r.graph, r.ambiguity))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Arc;

    #[test]
    fn readme_not_backend() {
        let r = IntentPipeline::default()
            .process("README dosyasını düzelt")
            .unwrap();
        assert!(!r.graph.nodes.values().any(|n| n.role == TaskRole::Backend));
        assert!(r.graph.nodes.values().any(|n| n.role == TaskRole::Edit));
    }

    #[test]
    fn model_intent_via_static_llm() {
        let json = r#"{"kind":"docs","confidence":0.95,"tags":["readme"],"language":"tr"}"#;
        let llm = Arc::new(StaticJsonLlm {
            content: json.into(),
        });
        let model = ModelIntentExtractor::new(llm);
        let intent = model.extract("README fix").unwrap();
        assert_eq!(intent.kind, IntentKind::Docs);
        assert!(intent.confidence > 0.9);
    }

    #[test]
    fn model_intent_preserves_structured_analysis() {
        let json = r#"{
            "kind":"bugfix",
            "confidence":0.91,
            "tags":["auth"],
            "language":"tr",
            "analysis":{
                "secondary":["refactor"],
                "goals":[{"description":"Login hatasını düzelt", "priority":"high"}],
                "constraints":[{"description":"mevcut mimariyi değiştirme", "mandatory":true}],
                "expected_outcomes":["regresyon testi geçer"],
                "risk_level":"high",
                "evidence":[{"claim":"bugfix", "source":"hatayı düzelt"}],
                "unknowns":["hata tekrar üretim adımları"]
            }
        }"#;
        let model = ModelIntentExtractor::new(Arc::new(StaticJsonLlm {
            content: json.into(),
        }));
        let intent = model.extract("Login hatasını düzelt").unwrap();
        assert_eq!(intent.analysis.secondary, vec![IntentKind::Refactor]);
        assert_eq!(intent.analysis.risk_level, RiskLevel::High);
        assert_eq!(intent.analysis.constraints.len(), 1);
        assert_eq!(intent.analysis.unknowns.len(), 1);
    }

    #[test]
    fn hybrid_model_keeps_heuristic_constraints_when_model_omits_them() {
        let json = r#"{"kind":"bugfix","confidence":0.95,"tags":[],"language":"tr"}"#;
        let model = ModelIntentExtractor::new(Arc::new(StaticJsonLlm {
            content: json.into(),
        }));
        let hybrid = HybridIntentExtractor::default().with_model(Box::new(model));
        let intent = hybrid
            .extract("Mevcut mimariyi değiştirmeden hatayı düzelt")
            .unwrap();
        assert!(intent.analysis.constraints.iter().any(|c| c.mandatory));
    }

    #[test]
    fn hybrid_replaces_synthetic_whole_input_goal_with_specific_goals() {
        let json = r#"{
            "kind": "bugfix",
            "confidence": 0.95,
            "tags": [],
            "language": "tr"
        }"#;

        let model = ModelIntentExtractor::new(Arc::new(StaticJsonLlm {
            content: json.into(),
        }));
        let hybrid = HybridIntentExtractor::default().with_model(Box::new(model));

        let input = "Login hatasını düzelt, README dosyasını güncelle";
        let intent = hybrid.extract(input).unwrap();

        assert!(
            intent.analysis.goals.len() >= 2,
            "İki ayrı eylem ayrı hedefler olarak korunmalı: {:?}",
            intent.analysis.goals
        );
        assert!(
            !intent.analysis.goals.iter().any(|goal| {
                normalize_for_matching(goal.description.trim()) == normalize_for_matching(input)
            }),
            "Sentetik tüm-mesaj hedefi daha spesifik hedeflerle birlikte kalmamalı"
        );
    }

    #[test]
    fn hybrid_intent_falls_back_on_failing_llm() {
        let model = ModelIntentExtractor::new(Arc::new(FailingLlm));
        let hybrid = HybridIntentExtractor::default().with_model(Box::new(model));
        let intent = hybrid.extract("README dosyasını düzelt").unwrap();
        assert_eq!(intent.kind, IntentKind::Docs);
    }

    #[test]
    fn evidence_origin_distinguishes_synthetic_from_heuristic() {
        // Model boş analysis döndürür → sentetik evidence üretir.
        let json = r#"{"kind":"docs","confidence":0.95,"tags":[],"language":"tr"}"#;
        let model = ModelIntentExtractor::new(Arc::new(StaticJsonLlm {
            content: json.into(),
        }));
        let hybrid = HybridIntentExtractor::default().with_model(Box::new(model));
        let intent = hybrid.extract("README dosyasını düzelt").unwrap();

        // Heuristic gerçek (HeuristicInferred) kanıt üretir; sentetik model
        // kanıtı birleştirmede baskın olmamalı.
        assert!(
            intent
                .analysis
                .evidence
                .iter()
                .any(|e| { matches!(e.origin, EvidenceOrigin::HeuristicInferred) }),
            "heuristic evidence should be present: {:?}",
            intent.analysis.evidence
        );
        // Sentetik "intent kind inferred as" claim'i heuristic varken kalmamalı.
        assert!(
            !intent.analysis.evidence.iter().any(|e| {
                matches!(e.origin, EvidenceOrigin::SyntheticFallback)
                    && normalize_for_matching(&e.claim).starts_with("intent kind inferred as")
            }),
            "synthetic fallback should not survive when heuristic evidence exists: {:?}",
            intent.analysis.evidence
        );
    }

    #[test]
    fn model_evidence_marked_as_model_inferred() {
        let json = r#"{
            "kind":"bugfix",
            "confidence":0.91,
            "tags":[],
            "language":"tr",
            "analysis":{
                "evidence":[{"claim":"login hatası", "source":"Login hatasını düzelt"}]
            }
        }"#;
        let model = ModelIntentExtractor::new(Arc::new(StaticJsonLlm {
            content: json.into(),
        }));
        let intent = model.extract("Login hatasını düzelt").unwrap();
        assert!(
            intent
                .analysis
                .evidence
                .iter()
                .all(|e| { matches!(e.origin, EvidenceOrigin::ModelInferred) }),
            "model-supplied evidence should be ModelInferred: {:?}",
            intent.analysis.evidence
        );
    }

    #[test]
    fn heuristic_uses_focused_open_file_without_inventing_paths() {
        let mut ctx = ProjectContextSnapshot::default();
        ctx.open_files.push("src/auth/login.rs".into());
        let intent = HeuristicExtractor
            .extract_with_context("bunu düzelt", &ctx)
            .unwrap();
        assert!(
            intent.analysis.evidence.iter().any(|e| {
                matches!(e.origin, EvidenceOrigin::ProjectContext)
                    && e.source.contains("src/auth/login.rs")
            }),
            "focused open file should appear as ProjectContext evidence: {:?}",
            intent.analysis.evidence
        );
        // Bağlamda olmayan yol üretilmemeli.
        assert!(!intent
            .analysis
            .evidence
            .iter()
            .any(|e| { e.source.contains("invented") || e.source.contains("unknown/path") }));
    }

    #[test]
    fn ambiguity_flags_synthetic_only_evidence_without_lowering_risk() {
        let mut intent = UserIntent::new("production verilerini sil", IntentKind::Feature, 0.8);
        intent.analysis.risk_level = RiskLevel::Critical;
        intent.analysis.evidence.push(IntentEvidence {
            claim: "intent kind inferred as Feature".into(),
            source: intent.raw_text.clone(),
            origin: EvidenceOrigin::SyntheticFallback,
        });
        let report = analyze_ambiguity(&intent);
        assert_eq!(report.decision_risk, RiskLevel::Critical);
        assert!(
            report.reasons.iter().any(|r| r.contains("synthetic")),
            "should note synthetic-only evidence: {:?}",
            report.reasons
        );
        assert!(report.needs_approval() || report.level == AmbiguityLevel::High);
    }

    #[test]
    fn model_requirements_via_static_llm() {
        let json = r#"{
            "summary":"Auth system",
            "functional":[{"title":"Authentication","description":"login","area":"auth"}],
            "domain_tags":["frontend","backend"],
            "acceptance":["user can login"],
            "unknowns":[]
        }"#;
        let llm = Arc::new(StaticJsonLlm {
            content: json.into(),
        });
        let ext = ModelRequirementExtractor::new(llm);
        let intent = UserIntent::new("auth", IntentKind::Feature, 0.8);
        let set = ext
            .extract(&intent, &ProjectContextSnapshot::default())
            .unwrap();
        assert_eq!(set.functional.len(), 1);
        assert_eq!(set.functional[0].area, FuncArea::Auth);
    }

    #[test]
    fn adapter_identity_export() {
        let r = IntentPipeline::default()
            .process("API endpoint ekle")
            .unwrap();
        let ids = export_to_task_layer(&r.graph, &IdentityTaskAdapter).unwrap();
        assert_eq!(ids.len(), r.graph.nodes.len());
    }

    #[test]
    fn auth_expands_requirement_tasks() {
        // "auth" yüksek risk sinyali üretir; odaklı bağlam olmadan NeedsContext döner.
        let mut ctx = ProjectContextSnapshot::default();
        ctx.open_files.push("src/auth/mod.rs".into());
        let r = IntentPipeline::default()
            .process_with_context("Kullanıcı girişi auth ekle", &ctx)
            .expect("auth feature with focused context should plan");
        assert!(r.graph.nodes.len() >= 5);
        assert!(r
            .graph
            .nodes
            .values()
            .any(|n| n.source_requirement.is_some()));
    }
}
