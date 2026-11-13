//! Strategy — task *üretmez*; üretilmiş TaskSpec listesini sadeleştirir / sıralar.

use crate::compilation::requirement_tasks::TaskSpec;
use crate::compilation::task_graph::TaskRole;
use crate::intent::RiskLevel;
use crate::requirement::RequirementSet;

/// Planın ne kadar ayrıntılı olması gerektiği. Bu sınıflandırma alan stratejisinden
/// ayrıdır: ör. hem FeatureSlice hem de Comprehensive bir plan olabilir.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PlanDepth {
    Minimal,
    Feature,
    Comprehensive,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CompileStrategy {
    DocsOrChore,
    Research,
    FocusedChange,
    FeatureSlice,
    FullstackProduct,
    Architecture,
}

impl PlanDepth {
    /// İstek karmaşıklığı ve riskine göre plan ayrıntısını belirler.
    pub fn select(req: &RequirementSet, risk: RiskLevel) -> Self {
        if matches!(risk, RiskLevel::High | RiskLevel::Critical)
            || req
                .domain_tags
                .iter()
                .any(|t| matches!(t.as_str(), "architecture" | "fullstack"))
            || req.functional.len() >= 4
            || req.entities.len() >= 3
            || req.non_functional.len() >= 2
        {
            return PlanDepth::Comprehensive;
        }
        if req.is_minimal()
            && req.unknowns.items.is_empty()
            && req.constraints.iter().all(|c| !c.hard)
        {
            PlanDepth::Minimal
        } else {
            PlanDepth::Feature
        }
    }
}

impl CompileStrategy {
    pub fn select(req: &RequirementSet) -> Self {
        if req.domain_tags.iter().any(|t| t == "docs" || t == "chore") {
            return CompileStrategy::DocsOrChore;
        }
        if req.domain_tags.iter().any(|t| t == "research") {
            return CompileStrategy::Research;
        }
        if req.domain_tags.iter().any(|t| t == "architecture")
            && !req.domain_tags.iter().any(|t| t == "fullstack")
        {
            return CompileStrategy::Architecture;
        }
        if req.domain_tags.iter().any(|t| t == "fullstack")
            || (req.needs_frontend() && req.needs_backend() && req.needs_database())
        {
            return CompileStrategy::FullstackProduct;
        }
        if req.needs_frontend() || req.needs_backend() || req.needs_auth() {
            return CompileStrategy::FeatureSlice;
        }
        CompileStrategy::FocusedChange
    }

    /// Üretilmiş task listesini stratejiye göre filtrele (üretim yok).
    /// Adaptive expansion zaten PlanDepth ile ölçeklenir; burada ek sadeleştirme yapılır.
    pub fn optimize(&self, specs: Vec<TaskSpec>) -> Vec<TaskSpec> {
        match self {
            CompileStrategy::DocsOrChore => specs
                .into_iter()
                .filter(|s| {
                    matches!(
                        s.node.role,
                        TaskRole::Analyze
                            | TaskRole::Edit
                            | TaskRole::Verification
                            | TaskRole::Custom
                    )
                })
                .collect(),
            CompileStrategy::Research => specs
                .into_iter()
                .filter(|s| {
                    matches!(
                        s.node.role,
                        TaskRole::Analyze
                            | TaskRole::Research
                            | TaskRole::Verification
                            | TaskRole::Custom
                    )
                })
                .collect(),
            // FocusedChange ve diğerleri: adaptive expansion zaten Minimal'de
            // Architecture üretmez; ek filtre gerekmez.
            _ => specs,
        }
    }
}
