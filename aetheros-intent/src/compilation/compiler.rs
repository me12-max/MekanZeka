//! RequirementSet → expand tasks → strategy optimize → TaskGraph.

use crate::compilation::dependency::DependencyKind;
use crate::compilation::strategy::CompileStrategy;
use crate::compilation::strategy::PlanDepth;
use crate::compilation::task_graph::{TaskGraph, TaskRole};
use crate::compilation::task_graph::{TaskNode, TaskPriority, TaskVerification};
use crate::constraints::Constraints;
use crate::errors::Result;
use crate::intent::RiskLevel;
use crate::requirement::RequirementSet;
use uuid::Uuid;

#[derive(Default)]
pub struct TaskGraphCompiler {
    pub constraints: Constraints,
}

impl TaskGraphCompiler {
    pub fn new(constraints: Constraints) -> Self {
        Self { constraints }
    }

    pub fn compile(&self, req: &RequirementSet) -> Result<TaskGraph> {
        self.compile_with_risk(req, RiskLevel::Low)
    }

    /// Risk-aware compilation. Existing `compile` callers keep their old API and
    /// receive the conservative low-risk default; the pipeline supplies actual risk.
    pub fn compile_with_risk(&self, req: &RequirementSet, risk: RiskLevel) -> Result<TaskGraph> {
        crate::validation::validate_domains(req, &self.constraints)?;
        let strategy = CompileStrategy::select(req);
        let depth = PlanDepth::select(req, risk);
        // Adaptive expansion: Minimal / Feature / Comprehensive task chains.
        let specs =
            crate::compilation::requirement_tasks::expand_requirement_set_with_depth(req, depth);
        let mut specs = strategy.optimize(specs);

        // High-risk / comprehensive plans explicitly schedule a risk/rollback review.
        // It is a planning task, not an authorization bypass; runtime approval stays separate.
        if matches!(depth, PlanDepth::Comprehensive) {
            let mut review = TaskNode::new(
                TaskRole::Architecture,
                "Review risks, constraints, and rollback strategy",
            )
            .with_capabilities(&["workspace_read", "ai_reasoning"]);
            review.description = "Identify impact, preserve hard constraints, and define a rollback or recovery approach before implementation.".into();
            review.priority = if risk == RiskLevel::Critical {
                TaskPriority::Critical
            } else {
                TaskPriority::High
            };
            review.verification = TaskVerification {
                method: Some("risk_checklist".into()),
                expected: Some("Risks, constraints, and recovery strategy are documented".into()),
                done: false,
            };
            specs.push(crate::compilation::requirement_tasks::TaskSpec {
                node: review,
                seq: 1,
            });
        }
        specs.sort_by_key(|s| (s.seq, s.node.title.clone()));

        let mut g = TaskGraph::new();
        let mut prev_by_source: std::collections::HashMap<Option<Uuid>, Uuid> =
            std::collections::HashMap::new();
        let mut last_global: Option<Uuid> = None;
        let mut analyze_id: Option<Uuid> = None;
        let mut ids = Vec::new();

        for spec in specs {
            let source = spec.node.source_requirement;
            let role = spec.node.role;
            let id = g.add_node(spec.node);

            if role == TaskRole::Analyze {
                analyze_id = Some(id);
                g.root = Some(id);
            }
            if role != TaskRole::Analyze {
                if let Some(a) = analyze_id {
                    if let Some(n) = g.nodes.get_mut(&id) {
                        n.parent = Some(a);
                    }
                }
            }

            if let Some(prev) = prev_by_source.get(&source) {
                g.add_edge(*prev, id, DependencyKind::FinishToStart)?;
            } else if let Some(prev) = last_global {
                if source.is_some() {
                    g.add_edge(prev, id, DependencyKind::Soft)?;
                } else if role != TaskRole::Analyze {
                    g.add_edge(prev, id, DependencyKind::FinishToStart)?;
                }
            }

            prev_by_source.insert(source, id);
            last_global = Some(id);
            ids.push(id);
        }

        if g.root.is_none() {
            g.root = ids.first().copied();
        }
        g.detect_cycle()?;
        Ok(g)
    }
}
