//! Stable, provider-agnostic contract for handing an Intent plan to a host runtime.
//!
//! This module does not execute tasks or authorize tools. The host runtime must
//! re-check permissions, approvals, sandbox rules, and tool availability.

use std::collections::HashSet;

use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::ambiguity::{AmbiguityLevel, RecommendedAction};
use crate::compilation::{schedule_execution, CompiledTask, DependencyKind, ExecutionSchedule};
use crate::errors::{IntentError, Result};
use crate::intent::{IntentKind, RiskLevel};
use crate::pipeline::{AcceptanceTraceabilityStatus, GoalTraceabilityStatus, PipelineResult};
use crate::requirement::{AcceptanceCriterion, Priority, VerificationMethod};

pub const INTENT_PLAN_CONTRACT_VERSION: u32 = 1;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct IntentPlanContract {
    pub contract_version: u32,
    /// User request used to produce this plan. Hosts should apply their own data policy.
    pub objective: String,
    pub intent: IntentContractSummary,
    pub ambiguity: AmbiguityContract,
    pub requirements: RequirementContractSummary,
    /// Ordered using the compiler's stable topological ordering.
    pub tasks: Vec<CompiledTask>,
    /// Keeps dependency semantics that cannot be represented by `depends_on` alone.
    pub dependencies: Vec<ContractDependency>,
    pub traceability: ContractTraceability,
    pub quality: PlanQualitySummary,
    pub warnings: Vec<String>,
    /// Scheduling proposal only; this is not a dispatch authorization or execution result.
    pub execution_schedule: ExecutionSchedule,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct IntentContractSummary {
    pub id: Uuid,
    pub kind: IntentKind,
    pub confidence: f32,
    pub language: Option<String>,
    pub tags: Vec<String>,
    pub risk_level: RiskLevel,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AmbiguityContract {
    pub level: AmbiguityLevel,
    pub recommended_action: RecommendedAction,
    pub decision_risk: RiskLevel,
    pub reasons: Vec<String>,
    pub clarifying_questions: Vec<String>,
    pub requires_approval: bool,
    pub requires_context: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RequirementContractSummary {
    pub id: Uuid,
    pub summary: String,
    pub priority: Priority,
    pub functional_requirement_ids: Vec<Uuid>,
    pub non_functional_requirement_ids: Vec<Uuid>,
    pub constraints: Vec<ContractConstraint>,
    pub acceptance_criteria: Vec<AcceptanceCriterion>,
    pub unknowns: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ContractConstraint {
    pub id: Uuid,
    pub text: String,
    pub hard: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ContractDependencyKind {
    FinishToStart,
    Soft,
    ParentChild,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ContractDependency {
    pub from: Uuid,
    pub to: Uuid,
    pub kind: ContractDependencyKind,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum GoalCoverageStatus {
    Covered,
    RequirementNotMatched,
    MatchedRequirementHasNoTask,
    InsufficientSignal,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AcceptanceLinkStatus {
    LinkedWithVerificationMethod,
    LinkedWithoutVerificationMethod,
    Unlinked,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GoalTraceabilityContract {
    pub goal: String,
    pub status: GoalCoverageStatus,
    pub requirement_ids: Vec<Uuid>,
    pub task_ids: Vec<Uuid>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ConstraintTraceabilityContract {
    pub constraint: String,
    pub mandatory: bool,
    pub captured_by_requirement: bool,
    pub matched_task_ids: Vec<Uuid>,
    pub preserved_by_task: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AcceptanceTraceabilityContract {
    pub criterion_id: Uuid,
    pub criterion: String,
    pub verification_method: Option<VerificationMethod>,
    pub task_ids: Vec<Uuid>,
    pub status: AcceptanceLinkStatus,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct ContractTraceability {
    pub goals: Vec<GoalTraceabilityContract>,
    pub constraints: Vec<ConstraintTraceabilityContract>,
    pub acceptance_criteria: Vec<AcceptanceTraceabilityContract>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PlanQualitySummary {
    pub goals_covered: usize,
    pub goals_missing: usize,
    pub requirements_covered: usize,
    pub requirements_missing: usize,
    pub constraints_preserved: usize,
    pub constraint_violations: usize,
    pub acceptance_criteria_covered: usize,
    pub acceptance_criteria_missing: usize,
    pub acceptance_coverage: f32,
    pub unsupported_assumptions: Vec<String>,
}

impl IntentPlanContract {
    /// Convert a completed pipeline result to a versioned integration contract.
    pub fn from_pipeline_result(
        objective: impl Into<String>,
        result: &PipelineResult,
        max_parallelism: usize,
    ) -> Result<Self> {
        let objective = objective.into();
        if objective.trim().is_empty() {
            return Err(IntentError::Compile(
                "integration contract objective must not be empty".into(),
            ));
        }

        // Keep the compiler's topological order: sorting by priority here could
        // move a dependent task before its prerequisite.
        let tasks = result.graph.to_compiled_tasks()?;

        let mut dependencies = result
            .graph
            .edges
            .iter()
            .map(|edge| ContractDependency {
                from: edge.from,
                to: edge.to,
                kind: match edge.kind {
                    DependencyKind::FinishToStart => ContractDependencyKind::FinishToStart,
                    DependencyKind::Soft => ContractDependencyKind::Soft,
                    DependencyKind::ParentChild => ContractDependencyKind::ParentChild,
                },
            })
            .collect::<Vec<_>>();
        dependencies.sort_by_key(|edge| (edge.from, edge.to, dependency_kind_rank(edge.kind)));

        let mut warnings = result.validation_warnings.clone();
        for goal in &result.consistency.goals_missing {
            warnings.push(format!("goal is not fully covered: '{goal}'"));
        }
        for requirement in &result.consistency.requirements_missing {
            warnings.push(format!("requirement has no matching task: '{requirement}'"));
        }
        for constraint in &result.consistency.constraint_violations {
            warnings.push(format!(
                "constraint preservation is not established: '{constraint}'"
            ));
        }
        for criterion in &result.consistency.acceptance_criteria_missing {
            warnings.push(format!(
                "acceptance criterion is not covered: '{criterion}'"
            ));
        }
        warnings.sort();
        warnings.dedup();

        let contract = Self {
            contract_version: INTENT_PLAN_CONTRACT_VERSION,
            objective,
            intent: IntentContractSummary {
                id: result.intent.id,
                kind: result.intent.kind,
                confidence: result.intent.confidence,
                language: result.intent.language.clone(),
                tags: result.intent.tags.clone(),
                risk_level: result.intent.analysis.risk_level,
            },
            ambiguity: AmbiguityContract {
                level: result.ambiguity.level,
                recommended_action: result.ambiguity.recommended_action,
                decision_risk: result.ambiguity.decision_risk,
                reasons: result.ambiguity.reasons.clone(),
                clarifying_questions: result.ambiguity.clarifying_questions.clone(),
                requires_approval: result.ambiguity.needs_approval(),
                requires_context: result.ambiguity.needs_context(),
            },
            requirements: RequirementContractSummary {
                id: result.requirements.id,
                summary: result.requirements.summary.clone(),
                priority: result.requirements.priority,
                functional_requirement_ids: result
                    .requirements
                    .functional
                    .iter()
                    .map(|item| item.id)
                    .collect(),
                non_functional_requirement_ids: result
                    .requirements
                    .non_functional
                    .iter()
                    .map(|item| item.id)
                    .collect(),
                constraints: result
                    .requirements
                    .constraints
                    .iter()
                    .map(|item| ContractConstraint {
                        id: item.id,
                        text: item.text.clone(),
                        hard: item.hard,
                    })
                    .collect(),
                acceptance_criteria: result.requirements.acceptance.clone(),
                unknowns: result.requirements.unknowns.items.clone(),
            },
            tasks,
            dependencies,
            traceability: ContractTraceability {
                goals: result
                    .consistency
                    .goal_traceability
                    .iter()
                    .map(|item| GoalTraceabilityContract {
                        goal: item.goal.clone(),
                        status: match item.status {
                            GoalTraceabilityStatus::Covered => GoalCoverageStatus::Covered,
                            GoalTraceabilityStatus::RequirementNotMatched => {
                                GoalCoverageStatus::RequirementNotMatched
                            }
                            GoalTraceabilityStatus::MatchedRequirementHasNoTask => {
                                GoalCoverageStatus::MatchedRequirementHasNoTask
                            }
                            GoalTraceabilityStatus::InsufficientSignal => {
                                GoalCoverageStatus::InsufficientSignal
                            }
                        },
                        requirement_ids: item.matched_requirement_ids.clone(),
                        task_ids: item.task_ids.clone(),
                    })
                    .collect(),
                constraints: result
                    .consistency
                    .constraint_traceability
                    .iter()
                    .map(|item| ConstraintTraceabilityContract {
                        constraint: item.constraint.clone(),
                        mandatory: item.mandatory,
                        captured_by_requirement: item.captured_by_requirement,
                        matched_task_ids: item.matched_task_ids.clone(),
                        preserved_by_task: item.preserved_by_task,
                    })
                    .collect(),
                acceptance_criteria: result
                    .consistency
                    .acceptance_traceability
                    .iter()
                    .map(|item| AcceptanceTraceabilityContract {
                        criterion_id: item.criterion_id,
                        criterion: item.criterion.clone(),
                        verification_method: item.verification_method,
                        task_ids: item.task_ids.clone(),
                        status: match item.status {
                            AcceptanceTraceabilityStatus::LinkedWithVerificationMethod => {
                                AcceptanceLinkStatus::LinkedWithVerificationMethod
                            }
                            AcceptanceTraceabilityStatus::LinkedWithoutVerificationMethod => {
                                AcceptanceLinkStatus::LinkedWithoutVerificationMethod
                            }
                            AcceptanceTraceabilityStatus::Unlinked => {
                                AcceptanceLinkStatus::Unlinked
                            }
                        },
                    })
                    .collect(),
            },
            quality: PlanQualitySummary {
                goals_covered: result.consistency.goals_covered.len(),
                goals_missing: result.consistency.goals_missing.len(),
                requirements_covered: result.consistency.requirements_covered.len(),
                requirements_missing: result.consistency.requirements_missing.len(),
                constraints_preserved: result.consistency.constraints_preserved.len(),
                constraint_violations: result.consistency.constraint_violations.len(),
                acceptance_criteria_covered: result.consistency.acceptance_criteria_covered.len(),
                acceptance_criteria_missing: result.consistency.acceptance_criteria_missing.len(),
                acceptance_coverage: result.consistency.acceptance_coverage,
                unsupported_assumptions: result.consistency.unsupported_assumptions.clone(),
            },
            warnings,
            execution_schedule: schedule_execution(&result.graph, max_parallelism)?,
        };
        contract.validate()?;
        Ok(contract)
    }

    /// Validate IDs and references before the contract is handed to another system.
    pub fn validate(&self) -> Result<()> {
        if self.contract_version != INTENT_PLAN_CONTRACT_VERSION {
            return Err(IntentError::Compile(format!(
                "unsupported intent plan contract version: {}",
                self.contract_version
            )));
        }
        if self.objective.trim().is_empty() {
            return Err(IntentError::Compile("contract objective is empty".into()));
        }
        if !self.intent.confidence.is_finite() || !(0.0..=1.0).contains(&self.intent.confidence) {
            return Err(IntentError::Compile(
                "intent confidence must be finite and within 0..=1".into(),
            ));
        }
        if self.tasks.is_empty() {
            return Err(IntentError::Compile("contract contains no tasks".into()));
        }
        if self.execution_schedule.max_parallelism == 0 {
            return Err(IntentError::Compile(
                "execution schedule parallelism must be greater than zero".into(),
            ));
        }

        let task_ids = self
            .tasks
            .iter()
            .map(|task| task.id)
            .collect::<HashSet<_>>();
        if task_ids.len() != self.tasks.len() {
            return Err(IntentError::Compile(
                "contract contains duplicate task IDs".into(),
            ));
        }
        let requirement_ids = self
            .requirements
            .functional_requirement_ids
            .iter()
            .chain(self.requirements.non_functional_requirement_ids.iter())
            .copied()
            .collect::<HashSet<_>>();
        for task in &self.tasks {
            if task.depends_on.iter().any(|id| !task_ids.contains(id)) {
                return Err(IntentError::Compile(format!(
                    "task '{}' references an unknown dependency",
                    task.title
                )));
            }
            if task
                .source_requirement
                .is_some_and(|id| !requirement_ids.contains(&id))
            {
                return Err(IntentError::Compile(format!(
                    "task '{}' references an unknown source requirement",
                    task.title
                )));
            }
        }
        for edge in &self.dependencies {
            if edge.from == edge.to
                || !task_ids.contains(&edge.from)
                || !task_ids.contains(&edge.to)
            {
                return Err(IntentError::Compile(
                    "contract dependency has an invalid endpoint".into(),
                ));
            }
        }
        for criterion in &self.traceability.acceptance_criteria {
            if criterion.task_ids.iter().any(|id| !task_ids.contains(id)) {
                return Err(IntentError::Compile(format!(
                    "acceptance criterion '{}' references an unknown task",
                    criterion.criterion
                )));
            }
        }
        for goal in &self.traceability.goals {
            if goal.task_ids.iter().any(|id| !task_ids.contains(id)) {
                return Err(IntentError::Compile(format!(
                    "goal '{}' references an unknown task",
                    goal.goal
                )));
            }
        }
        for constraint in &self.traceability.constraints {
            if constraint
                .matched_task_ids
                .iter()
                .any(|id| !task_ids.contains(id))
            {
                return Err(IntentError::Compile(format!(
                    "constraint '{}' references an unknown task",
                    constraint.constraint
                )));
            }
        }
        let schedule_ids = self
            .execution_schedule
            .ready_tasks
            .iter()
            .chain(self.execution_schedule.deferred_ready_tasks.iter())
            .chain(self.execution_schedule.waiting_tasks.iter())
            .chain(self.execution_schedule.already_blocked_tasks.iter())
            .chain(self.execution_schedule.running_tasks.iter())
            .chain(self.execution_schedule.completed_tasks.iter())
            .chain(self.execution_schedule.failed_tasks.iter())
            .chain(self.execution_schedule.skipped_tasks.iter());
        if schedule_ids.into_iter().any(|id| !task_ids.contains(id)) {
            return Err(IntentError::Compile(
                "execution schedule references an unknown task".into(),
            ));
        }
        if self.execution_schedule.blocked_tasks.iter().any(|item| {
            !task_ids.contains(&item.task_id) || !task_ids.contains(&item.dependency_id)
        }) {
            return Err(IntentError::Compile(
                "execution schedule contains an invalid dependency block".into(),
            ));
        }
        Ok(())
    }

    pub fn to_json(&self) -> Result<String> {
        self.validate()?;
        serde_json::to_string_pretty(self).map_err(|error| {
            IntentError::Compile(format!("contract serialization failed: {error}"))
        })
    }

    pub fn from_json(json: &str) -> Result<Self> {
        let contract: Self = serde_json::from_str(json).map_err(|error| {
            IntentError::Compile(format!("contract deserialization failed: {error}"))
        })?;
        contract.validate()?;
        Ok(contract)
    }
}

fn dependency_kind_rank(kind: ContractDependencyKind) -> u8 {
    match kind {
        ContractDependencyKind::FinishToStart => 0,
        ContractDependencyKind::Soft => 1,
        ContractDependencyKind::ParentChild => 2,
    }
}
