//! IntentPipeline — dondurulmuş sorumluluk sınırı.

use crate::ambiguity::{analyze_with_context as analyze_ambiguity, AmbiguityReport};
use crate::compilation::{TaskGraph, TaskGraphCompiler};
use crate::constraints::Constraints;
use crate::context::ProjectContextSnapshot;
use crate::errors::{IntentError, Result};
use crate::extraction::{HeuristicExtractor, HybridIntentExtractor, IntentExtractor};
use crate::intent::UserIntent;
use crate::requirement::{
    HybridRequirementExtractor, RequirementExtractor, RequirementSet, VerificationMethod,
};
use crate::validation::{
    note_evidence_reliability, validate_domains, validate_graph, validate_requirement_set_for_risk,
};
use std::collections::HashSet;
use uuid::Uuid;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ExtractorSource {
    Primary,
    HeuristicFallback,
}

#[derive(Debug, Clone)]
pub struct PipelineResult {
    pub intent: UserIntent,
    pub ambiguity: AmbiguityReport,
    pub requirements: RequirementSet,
    pub graph: TaskGraph,
    pub consistency: PlanConsistencyReport,
    /// Non-fatal validation and evidence-quality warnings surfaced to callers.
    pub validation_warnings: Vec<String>,
    /// Hangi çıkarıcının kullanıldığı (fallback şeffaflığı).
    pub extractor_source: ExtractorSource,
}

#[derive(Debug, Clone, Default)]
pub struct PlanConsistencyReport {
    pub goals_covered: Vec<String>,
    pub goals_missing: Vec<String>,
    /// Goal → requirement → task traceability. Empty or weak matches are never
    /// treated as covered merely because the goal contains no meaningful terms.
    pub goal_traceability: Vec<GoalTraceability>,
    pub requirements_covered: Vec<String>,
    pub requirements_missing: Vec<String>,
    pub constraints_preserved: Vec<String>,
    pub constraint_violations: Vec<String>,
    /// Shows whether a constraint was captured in requirements and which tasks
    /// explicitly carry its signal. Requirement capture alone is not preservation.
    pub constraint_traceability: Vec<ConstraintTraceability>,
    pub acceptance_criteria_covered: Vec<String>,
    pub acceptance_criteria_missing: Vec<String>,
    /// Acceptance criteria that are linked to task IDs and their declared verification method.
    pub acceptance_traceability: Vec<AcceptanceCriterionTraceability>,
    /// Non-critical criteria that are linked but do not declare how they will be verified.
    pub acceptance_criteria_missing_verification: Vec<String>,
    pub acceptance_coverage: f32,
    pub unsupported_assumptions: Vec<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum GoalTraceabilityStatus {
    Covered,
    RequirementNotMatched,
    MatchedRequirementHasNoTask,
    InsufficientSignal,
}

#[derive(Debug, Clone)]
pub struct GoalTraceability {
    pub goal: String,
    pub status: GoalTraceabilityStatus,
    pub matched_requirement_ids: Vec<Uuid>,
    pub matched_requirement_titles: Vec<String>,
    pub task_ids: Vec<Uuid>,
}

#[derive(Debug, Clone)]
pub struct ConstraintTraceability {
    pub constraint: String,
    pub mandatory: bool,
    pub captured_by_requirement: bool,
    pub matched_task_ids: Vec<Uuid>,
    pub preserved_by_task: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AcceptanceTraceabilityStatus {
    /// Criterion is attached to one or more tasks and declares a verification method.
    LinkedWithVerificationMethod,
    /// Criterion is attached to task(s), but no verification method is declared.
    LinkedWithoutVerificationMethod,
    /// Criterion is not attached to any task in the compiled graph.
    Unlinked,
}

#[derive(Debug, Clone)]
pub struct AcceptanceCriterionTraceability {
    pub criterion_id: Uuid,
    pub criterion: String,
    pub verification_method: Option<VerificationMethod>,
    pub task_ids: Vec<Uuid>,
    pub status: AcceptanceTraceabilityStatus,
}

/// Terms that usually contribute grammar rather than task meaning. This is not
/// semantic understanding; it only makes lexical matching less noisy.
///
/// Terms are normalized then lightly folded (`fold_term_for_matching`) so
/// "testleri" / "testler" / "test" can meet on the same stem without changing
/// exact goal equality elsewhere in the pipeline.
fn meaningful_terms(text: &str) -> HashSet<String> {
    const STOP_WORDS: &[&str] = &[
        // Turkish function words
        "bir",
        "bu",
        "şu",
        "o",
        "da",
        "de",
        "ki",
        "mi",
        "mı",
        "mu",
        "mü",
        "ve",
        "veya",
        "ile",
        "icin",
        "için",
        "olan",
        "olarak",
        "gibi",
        "daha",
        "kadar",
        "sonra",
        "once",
        "önce",
        "çok",
        "her",
        "hiç",
        "şey",
        "şeyi",
        "üzerine",
        "üzerinde",
        "hakkında",
        "karşı",
        "doğru",
        "yalnız",
        "sadece",
        // English function words
        "the",
        "and",
        "or",
        "for",
        "with",
        "from",
        "that",
        "this",
        "into",
        "then",
        "should",
        "must",
        "have",
        "has",
        "are",
        "was",
        "were",
        "been",
        "will",
        "can",
        "could",
        "would",
        "may",
        "might",
        "also",
        "only",
        "just",
        "about",
        "over",
        "under",
        "into",
        "onto",
    ];
    crate::intent::normalize_for_matching(text)
        .split_whitespace()
        .filter(|word| word.chars().count() > 2 && !STOP_WORDS.contains(word))
        .map(crate::intent::fold_term_for_matching)
        .filter(|word| word.chars().count() > 2)
        .collect()
}

/// Jaccard similarity avoids the old false positive where every word appears
/// somewhere across unrelated tasks. The score is against one candidate at a
/// time. It is intentionally a lexical proxy, not a claim of semantic proof.
fn lexical_similarity(source: &str, candidate: &str) -> f32 {
    use crate::intent::normalize_for_matching;
    let source_normalized = normalize_for_matching(source);
    let candidate_normalized = normalize_for_matching(candidate);
    if source_normalized.is_empty() || candidate_normalized.is_empty() {
        return 0.0;
    }
    let source_terms = meaningful_terms(&source_normalized);
    let candidate_terms = meaningful_terms(&candidate_normalized);
    if source_terms.is_empty() || candidate_terms.is_empty() {
        return 0.0;
    }
    if source_normalized == candidate_normalized {
        return 1.0;
    }
    let intersection = source_terms.intersection(&candidate_terms).count();
    let union = source_terms.union(&candidate_terms).count();
    if union == 0 {
        0.0
    } else {
        intersection as f32 / union as f32
    }
}

/// Measures how much of the goal's meaningful vocabulary is present in one
/// requirement candidate. Goal phrases are often intentionally narrower than
/// the requirement, which may describe the entire user request; Jaccard
/// similarity unfairly penalizes that valid containment. This remains lexical
/// evidence, not semantic proof.
fn goal_term_coverage(goal: &str, requirement: &str) -> f32 {
    let goal_terms = meaningful_terms(goal);
    let requirement_terms = meaningful_terms(requirement);
    if goal_terms.is_empty() || requirement_terms.is_empty() {
        return 0.0;
    }
    let matched = goal_terms.intersection(&requirement_terms).count();
    matched as f32 / goal_terms.len() as f32
}

fn check_plan_consistency(
    intent: &UserIntent,
    requirements: &RequirementSet,
    graph: &TaskGraph,
) -> PlanConsistencyReport {
    use crate::intent::normalize_for_matching;

    const GOAL_MATCH_THRESHOLD: f32 = 0.45;
    const CONSTRAINT_MATCH_THRESHOLD: f32 = 0.45;
    let mut report = PlanConsistencyReport::default();

    let mut requirement_candidates: Vec<(Uuid, String, String)> = requirements
        .functional
        .iter()
        .map(|r| {
            (
                r.id,
                r.title.clone(),
                format!("{} {}", r.title, r.description),
            )
        })
        .chain(
            requirements
                .non_functional
                .iter()
                .map(|r| (r.id, r.description.clone(), r.description.clone())),
        )
        .collect();
    requirement_candidates.sort_by(|a, b| a.1.cmp(&b.1).then_with(|| a.0.cmp(&b.0)));

    // Goal coverage is now linked through requirement IDs to actual task nodes.
    // A goal is not covered just because its words happen to occur in arbitrary tasks.
    for goal in &intent.analysis.goals {
        let goal_terms = meaningful_terms(&goal.description);
        let mut trace = GoalTraceability {
            goal: goal.description.clone(),
            status: GoalTraceabilityStatus::InsufficientSignal,
            matched_requirement_ids: Vec::new(),
            matched_requirement_titles: Vec::new(),
            task_ids: Vec::new(),
        };
        if goal_terms.is_empty() {
            report.goals_missing.push(goal.description.clone());
            report.goal_traceability.push(trace);
            continue;
        }

        for (id, title, candidate_text) in &requirement_candidates {
            if goal_term_coverage(&goal.description, candidate_text) >= GOAL_MATCH_THRESHOLD {
                trace.matched_requirement_ids.push(*id);
                trace.matched_requirement_titles.push(title.clone());
            }
        }
        if trace.matched_requirement_ids.is_empty() {
            trace.status = GoalTraceabilityStatus::RequirementNotMatched;
        } else {
            trace.task_ids = graph
                .nodes
                .values()
                .filter(|node| {
                    node.source_requirement
                        .is_some_and(|id| trace.matched_requirement_ids.contains(&id))
                })
                .map(|node| node.id)
                .collect();
            trace.task_ids.sort();
            trace.status = if trace.task_ids.is_empty() {
                GoalTraceabilityStatus::MatchedRequirementHasNoTask
            } else {
                GoalTraceabilityStatus::Covered
            };
        }
        if trace.status == GoalTraceabilityStatus::Covered {
            report.goals_covered.push(goal.description.clone());
        } else {
            report.goals_missing.push(goal.description.clone());
        }
        report.goal_traceability.push(trace);
    }

    for constraint in &intent.analysis.constraints {
        let captured_by_requirement = requirements.constraints.iter().any(|candidate| {
            lexical_similarity(&constraint.description, &candidate.text)
                >= CONSTRAINT_MATCH_THRESHOLD
        });
        // Do not combine tokens spread across unrelated tasks. At least one task
        // must carry a sufficiently similar constraint signal on its own.
        let mut matched_task_ids: Vec<Uuid> = graph
            .nodes
            .values()
            .filter(|node| {
                lexical_similarity(
                    &constraint.description,
                    &format!("{} {}", node.title, node.description),
                ) >= CONSTRAINT_MATCH_THRESHOLD
            })
            .map(|node| node.id)
            .collect();
        matched_task_ids.sort();
        let preserved_by_task = !matched_task_ids.is_empty();
        let trace = ConstraintTraceability {
            constraint: constraint.description.clone(),
            mandatory: constraint.mandatory,
            captured_by_requirement,
            matched_task_ids,
            preserved_by_task,
        };
        if preserved_by_task {
            report
                .constraints_preserved
                .push(constraint.description.clone());
        } else if constraint.mandatory {
            report
                .constraint_violations
                .push(constraint.description.clone());
        }
        report.constraint_traceability.push(trace);
    }

    // Requirement → task traceability remains ID-based.
    for requirement in &requirements.functional {
        let covered = graph
            .nodes
            .values()
            .any(|n| n.source_requirement == Some(requirement.id));
        if covered {
            report.requirements_covered.push(requirement.title.clone());
        } else {
            report.requirements_missing.push(requirement.title.clone());
        }
    }
    for requirement in &requirements.non_functional {
        let covered = graph
            .nodes
            .values()
            .any(|n| n.source_requirement == Some(requirement.id));
        let label = requirement.description.clone();
        if covered {
            report.requirements_covered.push(label);
        } else {
            report.requirements_missing.push(label);
        }
    }

    let total = requirements.acceptance.len();
    for acceptance in &requirements.acceptance {
        let criterion = normalize_for_matching(&acceptance.text);
        let mut task_ids: Vec<Uuid> = graph
            .nodes
            .values()
            .filter(|node| {
                node.acceptance_criteria
                    .iter()
                    .any(|candidate| normalize_for_matching(candidate) == criterion)
            })
            .map(|node| node.id)
            .collect();
        task_ids.sort();
        let linked = !task_ids.is_empty();
        if linked {
            report
                .acceptance_criteria_covered
                .push(acceptance.text.clone());
        } else {
            report
                .acceptance_criteria_missing
                .push(acceptance.text.clone());
        }
        if acceptance.verification.is_none() {
            report
                .acceptance_criteria_missing_verification
                .push(acceptance.text.clone());
        }
        let status = if !linked {
            AcceptanceTraceabilityStatus::Unlinked
        } else if acceptance.verification.is_none() {
            AcceptanceTraceabilityStatus::LinkedWithoutVerificationMethod
        } else {
            AcceptanceTraceabilityStatus::LinkedWithVerificationMethod
        };
        report
            .acceptance_traceability
            .push(AcceptanceCriterionTraceability {
                criterion_id: acceptance.id,
                criterion: acceptance.text.clone(),
                verification_method: acceptance.verification,
                task_ids,
                status,
            });
    }
    let covered = report.acceptance_criteria_covered.len();
    report.acceptance_coverage = if total == 0 {
        1.0
    } else {
        covered as f32 / total as f32
    };
    // Unknowns are surfaced separately by RequirementSet; no explicit assumption
    // collection exists yet, so they are not silently relabelled as assumptions.
    report
}

pub struct IntentPipeline {
    pub intent_extractor: Box<dyn IntentExtractor>,
    pub requirement_extractor: Box<dyn RequirementExtractor>,
    pub compiler: TaskGraphCompiler,
    pub block_on_high_ambiguity: bool,
}

impl Default for IntentPipeline {
    fn default() -> Self {
        Self {
            intent_extractor: Box::new(HybridIntentExtractor::default()),
            requirement_extractor: Box::new(HybridRequirementExtractor::default()),
            compiler: TaskGraphCompiler::default(),
            block_on_high_ambiguity: true,
        }
    }
}

impl IntentPipeline {
    pub fn new(constraints: Constraints) -> Self {
        Self {
            compiler: TaskGraphCompiler::new(constraints),
            ..Default::default()
        }
    }

    /// Production pipeline: model-backed hybrid intent extractor (heuristic last resort).
    pub fn production(model: Box<dyn IntentExtractor>, constraints: Constraints) -> Self {
        use crate::extraction::{ExtractionPolicy, HybridIntentExtractor};
        Self {
            intent_extractor: Box::new(
                HybridIntentExtractor::default()
                    .with_model(model)
                    .with_policy(ExtractionPolicy::Production),
            ),
            requirement_extractor: Box::new(HybridRequirementExtractor::default()),
            compiler: TaskGraphCompiler::new(constraints),
            block_on_high_ambiguity: true,
        }
    }

    pub fn with_intent_extractor(mut self, e: Box<dyn IntentExtractor>) -> Self {
        self.intent_extractor = e;
        self
    }

    pub fn with_requirement_extractor(mut self, e: Box<dyn RequirementExtractor>) -> Self {
        self.requirement_extractor = e;
        self
    }

    pub fn process(&self, input: &str) -> Result<PipelineResult> {
        self.process_with_context(input, &ProjectContextSnapshot::default())
    }

    pub fn process_with_context(
        &self,
        input: &str,
        ctx: &ProjectContextSnapshot,
    ) -> Result<PipelineResult> {
        // --- Intent extraction with disciplined fallback ---
        // Only fall back on Extraction / EmptyInput style failures.
        // Constraint / validation / other errors must not be swallowed.
        let (intent, extractor_source) =
            match self.intent_extractor.extract_with_context(input, ctx) {
                Ok(i) => (i, ExtractorSource::Primary),
                Err(IntentError::Extraction(_)) | Err(IntentError::EmptyInput) => {
                    // Fallback da bağlamı alır; uydurma yok, yalnızca ilgili sinyal.
                    let fallback = HeuristicExtractor.extract_with_context(input, ctx)?;
                    (fallback, ExtractorSource::HeuristicFallback)
                }
                Err(other) => return Err(other),
            };

        let ambiguity = analyze_ambiguity(&intent, ctx);

        // --- Gate 1: explicit approval for critical risk ---
        // Onay, araç yetkilendirmesini devre dışı bırakmaz; yalnızca planın
        // yürütülmeden önce insan onayı beklediğini bildirir.
        if self.block_on_high_ambiguity && ambiguity.needs_approval() {
            let scope = {
                let mut s = vec![format!("risk={:?}", ambiguity.decision_risk)];
                s.extend(intent.analysis.constraints.iter().map(|c| {
                    format!(
                        "constraint: {}{}",
                        c.description,
                        if c.mandatory { " (mandatory)" } else { "" }
                    )
                }));
                if !intent.analysis.expected_outcomes.is_empty() {
                    s.push(format!(
                        "expected_outcomes: {}",
                        intent.analysis.expected_outcomes.join("; ")
                    ));
                }
                s.push(format!("raw_intent: {}", intent.raw_text));
                s
            };
            return Err(IntentError::NeedsApproval {
                summary: ambiguity
                    .clarifying_questions
                    .first()
                    .cloned()
                    .unwrap_or_else(|| {
                        "Kritik riskli işlem için yürütme öncesi onay gerekli".into()
                    }),
                scope,
                risk: format!("{:?}", ambiguity.decision_risk),
            });
        }

        // --- Gate 2: clarifying questions ---
        if self.block_on_high_ambiguity
            && matches!(
                ambiguity.recommended_action,
                crate::ambiguity::RecommendedAction::AskClarifyingQuestion
            )
        {
            return Err(IntentError::Ambiguous(
                ambiguity.clarifying_questions.join(" | "),
            ));
        }

        // --- Gate 3: high-risk context gathering ---
        // GatherContext her zaman kullanıcıya soru sormaz; yeterli bağlam yoksa
        // planlamayı durdurur. Odak (açık dosya / tek yol / kurallar) gelince devam.
        if self.block_on_high_ambiguity
            && ambiguity.needs_context()
            && !ambiguity.context_is_sufficient(ctx)
        {
            let mut questions = ambiguity.clarifying_questions.clone();
            if questions.is_empty() {
                questions.push(
                    "Yüksek riskli değişiklik için hedef dosya, ilgili modül veya proje kurallarını belirtin."
                        .into(),
                );
            }
            // Bağlam toplama ipuçları (yinelenmesin)
            let hints = [
                "Hangi dosya veya modül etkilenecek?",
                "Bu değişiklik için uyulması gereken kural veya kısıt var mı?",
            ];
            for hint in hints {
                if !questions
                    .iter()
                    .any(|q| q.contains(hint) || hint.contains(q.as_str()))
                {
                    questions.push(hint.into());
                }
            }
            return Err(IntentError::NeedsContext {
                reasons: if ambiguity.reasons.is_empty() {
                    "high-risk change requires focused project context before planning".into()
                } else {
                    ambiguity.reasons.join("; ")
                },
                questions,
            });
        }

        let requirements = self.requirement_extractor.extract(&intent, ctx)?;
        validate_domains(&requirements, &self.compiler.constraints)?;
        let mut report =
            validate_requirement_set_for_risk(&requirements, intent.analysis.risk_level);
        // Kanıt güvenilirliği yalnızca uyarı üretir; güvenlik gate'lerini gevşetmez.
        note_evidence_reliability(&intent, &mut report);
        if !report.ok {
            return Err(IntentError::InvalidRequirement(report.errors.join("; ")));
        }

        let graph = self
            .compiler
            .compile_with_risk(&requirements, intent.analysis.risk_level)?;
        let graph_report = validate_graph(&graph, &self.compiler.constraints)?;
        // Keep non-fatal warnings observable instead of dropping the validation report.
        report.warnings.extend(graph_report.warnings);
        let consistency = check_plan_consistency(&intent, &requirements, &graph);
        // A linked criterion is not proof that it has been executed. Surface missing
        // verification methods so downstream consumers can request or define one.
        for criterion in &consistency.acceptance_criteria_missing_verification {
            report.warnings.push(format!(
                "acceptance criterion has no declared verification method: '{criterion}'"
            ));
        }

        if !consistency.constraint_violations.is_empty() {
            return Err(IntentError::Validation(format!(
                "mandatory intent constraints not preserved: {}",
                consistency.constraint_violations.join(", ")
            )));
        }
        if !consistency.requirements_missing.is_empty() {
            return Err(IntentError::Validation(format!(
                "requirements not traceable to tasks: {}",
                consistency.requirements_missing.join(", ")
            )));
        }
        if !consistency.acceptance_criteria_missing.is_empty() {
            return Err(IntentError::Validation(format!(
                "acceptance criteria not traceable to tasks: {}",
                consistency.acceptance_criteria_missing.join(", ")
            )));
        }

        // --- Gate 4: critical / high-priority goals must be covered ---
        // Text benzerliği zayıf bir proxy; yine de High/Critical hedefler için
        // boş bırakılamaz. ID tabanlı izleme requirement tarafında zaten var.
        let critical_goals_missing: Vec<&String> = intent
            .analysis
            .goals
            .iter()
            .filter(|g| {
                matches!(
                    g.priority,
                    crate::requirement::Priority::High | crate::requirement::Priority::Critical
                ) && consistency
                    .goals_missing
                    .iter()
                    .any(|m| m == &g.description)
            })
            .map(|g| &g.description)
            .collect();
        if !critical_goals_missing.is_empty() {
            return Err(IntentError::Validation(format!(
                "critical goals not covered by plan: {}",
                critical_goals_missing
                    .iter()
                    .map(|s| s.as_str())
                    .collect::<Vec<_>>()
                    .join("; ")
            )));
        }

        Ok(PipelineResult {
            intent,
            ambiguity,
            requirements,
            graph,
            consistency,
            validation_warnings: report.warnings,
            extractor_source,
        })
    }
}

#[cfg(test)]
mod consistency_matching_tests {
    use super::{goal_term_coverage, lexical_similarity, meaningful_terms};
    use crate::intent::fold_term_for_matching;

    #[test]
    fn lexical_match_does_not_combine_unrelated_task_words() {
        let score = lexical_similarity("delete user data", "delete database index");
        assert!(
            score < 0.45,
            "unrelated tasks must not imply goal coverage: {score}"
        );
    }

    #[test]
    fn exact_goal_text_matches_strongly() {
        assert_eq!(
            lexical_similarity("README dosyasını düzelt", "README dosyasını düzelt"),
            1.0
        );
    }

    #[test]
    fn goal_phrase_is_covered_when_contained_in_broader_requirement() {
        let score = goal_term_coverage(
            "regresyon testi ekle",
            "Production güvenlik açığını düzelt ve regresyon testi ekle",
        );
        assert_eq!(score, 1.0);
    }

    #[test]
    fn goal_coverage_does_not_match_unrelated_requirement() {
        let score = goal_term_coverage("regresyon testi ekle", "database index oluştur");
        assert_eq!(score, 0.0);
    }

    #[test]
    fn grammar_only_text_has_no_meaningful_signal() {
        assert!(meaningful_terms("ve ile bir bu").is_empty());
    }

    #[test]
    fn turkish_plural_case_folds_for_coverage_without_collapsing_verbs() {
        // "testleri" and "testler" should meet on a shared stem for coverage.
        let score = goal_term_coverage("mevcut testleri koru", "mevcut testler korunacak");
        assert!(
            score >= 0.45,
            "plural/case variants of the same noun should still cover: {score}"
        );
        // Short action verbs must not be over-stripped.
        assert_eq!(fold_term_for_matching("ekle"), "ekle");
        assert_eq!(fold_term_for_matching("düzelt"), "düzelt");
        assert_eq!(fold_term_for_matching("testleri"), "test");
        assert_eq!(fold_term_for_matching("kullanıcı"), "kullanıcı"); // no false strip
    }

    #[test]
    fn english_goal_covers_broader_requirement() {
        let score = goal_term_coverage(
            "add regression tests",
            "Fix the production auth bug and add regression tests",
        );
        assert_eq!(score, 1.0);
    }
}
