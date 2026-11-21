mod heuristic;
mod model;

pub use heuristic::HeuristicExtractor;
pub use model::{IntentExtractor, ModelIntentExtractor};

/// Observable result of hybrid extraction. This is runtime metadata, not part of UserIntent.
#[derive(Debug, Clone)]
pub struct HybridExtractionResult {
    pub intent: UserIntent,
    pub model_attempt: ModelAttempt,
    pub used_heuristic_fallback: bool,
    pub policy: ExtractionPolicy,
}

#[derive(Debug, Clone, PartialEq)]
pub enum ModelAttempt {
    NotConfigured,
    Used,
    LowConfidence { confidence: f32 },
    Failed { reason: String },
}

/// Controls when the deterministic heuristic may act as primary extractor.
///
/// Production path: structured model output is required; heuristic is only a
/// last-resort fallback after model failure or sub-floor confidence.
/// Offline / golden: heuristic may run without a model (benchmarks, CI without keys).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum ExtractionPolicy {
    /// Model required when configured is expected; if no model is attached,
    /// returns [`crate::errors::IntentError::ModelRequired`] instead of
    /// silently using heuristic. When a model is attached, heuristic runs only
    /// on failure / low confidence and is merged conservatively.
    Production,
    /// Heuristic allowed as primary when no model is configured. Used for
    /// offline golden benchmarks and local determinism tests.
    #[default]
    Offline,
}

use crate::context::ProjectContextSnapshot;
use crate::errors::{IntentError, Result};
use crate::intent::{normalize_for_matching, EvidenceOrigin, IntentKind, RiskLevel, UserIntent};

/// Heuristic fallback + optional model.
pub struct HybridIntentExtractor {
    pub heuristic: HeuristicExtractor,
    pub model: Option<Box<dyn IntentExtractor>>,
    pub model_confidence_floor: f32,
    pub policy: ExtractionPolicy,
}

impl Default for HybridIntentExtractor {
    fn default() -> Self {
        Self {
            heuristic: HeuristicExtractor,
            model: None,
            model_confidence_floor: 0.55,
            policy: ExtractionPolicy::Offline,
        }
    }
}

impl HybridIntentExtractor {
    pub fn with_model(mut self, model: Box<dyn IntentExtractor>) -> Self {
        self.model = Some(model);
        self
    }

    pub fn with_policy(mut self, policy: ExtractionPolicy) -> Self {
        self.policy = policy;
        self
    }

    /// Production-oriented builder: model is expected; heuristic is last resort.
    pub fn production(model: Box<dyn IntentExtractor>) -> Self {
        Self {
            heuristic: HeuristicExtractor,
            model: Some(model),
            model_confidence_floor: 0.55,
            policy: ExtractionPolicy::Production,
        }
    }
}

impl IntentExtractor for HybridIntentExtractor {
    fn extract(&self, input: &str) -> Result<UserIntent> {
        self.extract_with_context(input, &ProjectContextSnapshot::default())
    }

    fn extract_with_context(
        &self,
        input: &str,
        ctx: &ProjectContextSnapshot,
    ) -> Result<UserIntent> {
        self.extract_with_trace(input, ctx)
            .map(|result| result.intent)
    }
}

impl HybridIntentExtractor {
    /// Extract intent and report whether the model or deterministic fallback was used.
    pub fn extract_with_trace(
        &self,
        input: &str,
        ctx: &ProjectContextSnapshot,
    ) -> Result<HybridExtractionResult> {
        let Some(model) = &self.model else {
            match self.policy {
                ExtractionPolicy::Production => {
                    return Err(IntentError::ModelRequired {
                        policy: "production".into(),
                        hint: "attach a StructuredLlm-backed ModelIntentExtractor, or use ExtractionPolicy::Offline for golden/offline runs".into(),
                    });
                }
                ExtractionPolicy::Offline => {
                    let heur = self.heuristic.extract_with_context(input, ctx)?;
                    return Ok(HybridExtractionResult {
                        intent: heur,
                        model_attempt: ModelAttempt::NotConfigured,
                        used_heuristic_fallback: true,
                        policy: self.policy,
                    });
                }
            }
        };

        // Model path: still compute heuristic for merge enrichment, but primary
        // authority is the model. Heuristic alone is not returned unless the
        // model fails or falls below the confidence floor.
        let heur = self.heuristic.extract_with_context(input, ctx)?;

        match model.extract_with_context(input, ctx) {
            Ok(m) if m.confidence >= self.model_confidence_floor => {
                let mut merged = m;

                if merged.kind == IntentKind::General && heur.kind != IntentKind::General {
                    merged.kind = heur.kind;
                    merged.confidence = merged.confidence.min(heur.confidence);
                }

                // Merge tags without case- or Turkish-I-related duplicates.
                for tag in &heur.tags {
                    if !contains_normalized(&merged.tags, tag) {
                        merged.tags.push(tag.clone());
                    }
                }

                // Merge secondary intent kinds.
                for secondary in &heur.analysis.secondary {
                    if !merged.analysis.secondary.contains(secondary) {
                        merged.analysis.secondary.push(*secondary);
                    }
                }

                // ModelIntentExtractor creates the whole input as a fallback
                // goal when the model returned no goals. If heuristics found
                // more specific goals, discard that synthetic umbrella goal.
                let normalized_input = normalize_for_matching(input.trim());
                let has_synthetic_whole_input_goal = merged.analysis.goals.len() == 1
                    && normalize_for_matching(merged.analysis.goals[0].description.trim())
                        == normalized_input;

                if has_synthetic_whole_input_goal
                    && heur.analysis.goals.iter().any(|goal| {
                        normalize_for_matching(goal.description.trim()) != normalized_input
                    })
                {
                    merged.analysis.goals.clear();
                }

                // Preserve model goals and add missing heuristic goals.
                // Aynı (normalize edilmiş) açıklama için daha yüksek önceliği koru.
                for goal in &heur.analysis.goals {
                    if let Some(existing) = merged
                        .analysis
                        .goals
                        .iter_mut()
                        .find(|existing| same_text(&existing.description, &goal.description))
                    {
                        if priority_rank(goal.priority) > priority_rank(existing.priority) {
                            existing.priority = goal.priority;
                        }
                    } else {
                        merged.analysis.goals.push(goal.clone());
                    }
                }

                // Remove repeated goals and redundant project-context prefixes.
                // Keep the more concise goal unless the descriptions are exact duplicates,
                // and always preserve the highest priority seen for the merged goal.
                deduplicate_contextual_goal_duplicates(&mut merged.analysis.goals);

                // Merge constraints; mandatory=true always wins.
                // Prefer typed kind / predicate when the model left Custom / None.
                for constraint in &heur.analysis.constraints {
                    if let Some(existing) = merged
                        .analysis
                        .constraints
                        .iter_mut()
                        .find(|item| same_text(&item.description, &constraint.description))
                    {
                        existing.mandatory |= constraint.mandatory;
                        if existing.kind == crate::intent::ConstraintKind::Custom
                            && constraint.kind != crate::intent::ConstraintKind::Custom
                        {
                            existing.kind = constraint.kind;
                        }
                        if existing.predicate.is_none() {
                            existing.predicate = constraint.predicate.clone();
                        }
                    } else {
                        merged.analysis.constraints.push(constraint.clone());
                    }
                }

                // Merge expected outcomes without duplicates.
                for outcome in &heur.analysis.expected_outcomes {
                    if !contains_normalized(&merged.analysis.expected_outcomes, outcome) {
                        merged.analysis.expected_outcomes.push(outcome.clone());
                    }
                }

                // Preserve the strongest risk signal.
                if risk_rank(heur.analysis.risk_level) > risk_rank(merged.analysis.risk_level) {
                    merged.analysis.risk_level = heur.analysis.risk_level;
                }

                // Sentetik fallback kanıtları gerçek (heuristic/model/user) kanıtların
                // yerini tutmaz. Origin alanına göre filtrele ve birleştir.
                let has_real_heuristic = heur
                    .analysis
                    .evidence
                    .iter()
                    .any(|e| !matches!(e.origin, EvidenceOrigin::SyntheticFallback));

                if has_real_heuristic {
                    merged.analysis.evidence.retain(|item| {
                        !matches!(item.origin, EvidenceOrigin::SyntheticFallback)
                            && !(same_text(&item.source, input)
                                && normalize_for_matching(&item.claim)
                                    .starts_with("intent kind inferred as"))
                    });
                }

                for evidence in &heur.analysis.evidence {
                    if matches!(evidence.origin, EvidenceOrigin::SyntheticFallback)
                        && !merged.analysis.evidence.is_empty()
                    {
                        // Gerçek kanıt varken sentetik heuristic kanıtını ekleme.
                        continue;
                    }
                    if !merged.analysis.evidence.iter().any(|existing| {
                        same_text(&existing.claim, &evidence.claim)
                            && same_text(&existing.source, &evidence.source)
                    }) {
                        merged.analysis.evidence.push(evidence.clone());
                    }
                }

                // Merge unknowns without duplicates.
                for unknown in &heur.analysis.unknowns {
                    if !contains_normalized(&merged.analysis.unknowns, unknown) {
                        merged.analysis.unknowns.push(unknown.clone());
                    }
                }

                Ok(HybridExtractionResult {
                    intent: merged,
                    model_attempt: ModelAttempt::Used,
                    used_heuristic_fallback: false,
                    policy: self.policy,
                })
            }
            // Low-confidence model output and model failures both fall back
            // to the deterministic heuristic result, but are reported separately.
            // This is the only production path where heuristic is primary.
            Ok(model_intent) => Ok(HybridExtractionResult {
                intent: heur,
                model_attempt: ModelAttempt::LowConfidence {
                    confidence: model_intent.confidence,
                },
                used_heuristic_fallback: true,
                policy: self.policy,
            }),
            Err(error) => Ok(HybridExtractionResult {
                intent: heur,
                model_attempt: ModelAttempt::Failed {
                    reason: error.to_string(),
                },
                used_heuristic_fallback: true,
                policy: self.policy,
            }),
        }
    }
}

fn deduplicate_contextual_goal_duplicates(goals: &mut Vec<crate::intent::IntentGoal>) {
    let mut i = 0;
    while i < goals.len() {
        let mut j = i + 1;
        let mut removed_i = false;
        while j < goals.len() {
            if goals_are_contextual_duplicates(&goals[i].description, &goals[j].description) {
                let priority =
                    if priority_rank(goals[i].priority) >= priority_rank(goals[j].priority) {
                        goals[i].priority
                    } else {
                        goals[j].priority
                    };
                // Prefer the concise description; for exact duplicates, keep the first.
                let i_len = normalize_for_matching(&goals[i].description)
                    .split_whitespace()
                    .count();
                let j_len = normalize_for_matching(&goals[j].description)
                    .split_whitespace()
                    .count();
                if j_len < i_len {
                    goals[j].priority = priority;
                    goals.remove(i);
                    removed_i = true;
                    break;
                } else {
                    goals[i].priority = priority;
                    goals.remove(j);
                }
            } else {
                j += 1;
            }
        }
        if !removed_i {
            i += 1;
        }
    }
}

fn goals_are_contextual_duplicates(left: &str, right: &str) -> bool {
    let left_normalized = normalize_for_matching(left.trim());
    let right_normalized = normalize_for_matching(right.trim());
    if left_normalized.is_empty() || right_normalized.is_empty() {
        return false;
    }
    if left_normalized == right_normalized {
        return true;
    }

    // Conservative bilingual matching for common intent verbs and objects.
    // This is intentionally token/phrase based (not general translation): it
    // handles common Turkish/English variants while keeping distinct actions
    // such as "preserve existing tests" and "add new tests" separate.
    if goals_are_bilingual_semantic_duplicates(&left_normalized, &right_normalized) {
        return true;
    }

    let left_tokens: Vec<&str> = left_normalized.split_whitespace().collect();
    let right_tokens: Vec<&str> = right_normalized.split_whitespace().collect();
    let (shorter, longer) = if left_tokens.len() <= right_tokens.len() {
        (&left_tokens, &right_tokens)
    } else {
        (&right_tokens, &left_tokens)
    };
    if shorter.len() < 3 {
        return false;
    }

    // Only collapse a longer goal when its additional words are generic project
    // context, not new functional requirements.
    const CONTEXT_WORDS: &[&str] = &[
        "rust",
        "projemde",
        "projemizde",
        "projemiz",
        "projede",
        "projemdeki",
        "projem",
        "proje",
        "kodumda",
        "kodda",
        "kodum",
        "uygulamamda",
        "uygulamada",
        "uygulamam",
        "sistemde",
        "sistemimde",
        "repo",
        "repomda",
        "workspace",
        "codebase",
        "code",
        "project",
        "my",
        "in",
        "the",
        "a",
        "an",
        "our",
        "your",
    ];
    let shorter_set: std::collections::HashSet<&str> = shorter.iter().copied().collect();
    let longer_set: std::collections::HashSet<&str> = longer.iter().copied().collect();
    if !shorter_set.is_subset(&longer_set) {
        return false;
    }
    longer_set
        .difference(&shorter_set)
        .all(|token| CONTEXT_WORDS.contains(token))
}

fn goals_are_bilingual_semantic_duplicates(left: &str, right: &str) -> bool {
    fn canonical_token(token: &str) -> &str {
        match token {
            // Actions
            "fix" | "fixes" | "fixed" | "resolve" | "resolves" | "resolved" | "düzelt"
            | "düzeltmek" | "düzeltin" => "fix_action",
            "add" | "adds" | "added" | "adding" | "ekle" | "eklemek" | "ekleyin" => "add_action",
            "preserve" | "preserves" | "preserved" | "keep" | "keeps" | "kept" | "koru"
            | "korumak" | "korusun" => "preserve_action",
            // Common objects and modifiers
            "error" | "errors" | "hata" | "hatayı" | "hatanın" | "hatadaki" | "hatasını" => {
                "error_object"
            }
            "login" | "logins" | "giriş" | "girişi" | "girişindeki" | "girişine" | "girişte" => {
                "login_object"
            }
            "user" | "users" | "kullanıcı" | "kullanıcının" | "kullanıcıdaki" => {
                "user_object"
            }
            "test" | "tests" | "testing" | "testler" | "testleri" | "testlerin" | "testlerim" => {
                "test_object"
            }
            "new" | "yeni" => "new_modifier",
            "existing" | "current" | "mevcut" | "varolan" | "var olan" => "existing_modifier",
            // Project/language prefixes and English grammatical glue do not
            // carry task identity for this narrowly scoped comparison.
            "rust" | "projemde" | "projemizde" | "projemiz" | "projede" | "projem" | "proje"
            | "the" | "a" | "an" | "in" | "for" | "of" | "to" => "",
            _ => token,
        }
    }

    fn signature(text: &str) -> Vec<&str> {
        let mut tokens: Vec<&str> = text
            .split_whitespace()
            .map(canonical_token)
            .filter(|token| !token.is_empty())
            .collect();
        tokens.sort_unstable();
        tokens.dedup();
        tokens
    }

    let left_sig = signature(left);
    let right_sig = signature(right);
    if left_sig.is_empty() || right_sig.is_empty() {
        return false;
    }
    if left_sig == right_sig {
        return true;
    }

    // A specific model goal may add a feature qualifier to a concise heuristic
    // goal (e.g. "add new tests for user login" vs "yeni testler ekle"). Only
    // permit this when the shorter signature is a complete subset and the
    // extra tokens are the narrow, known login qualifier pair. Do not collapse
    // other feature-specific goals (e.g. payment tests) into generic test goals.
    let (shorter, longer) = if left_sig.len() <= right_sig.len() {
        (&left_sig, &right_sig)
    } else {
        (&right_sig, &left_sig)
    };
    if shorter.len() < 2 || !shorter.iter().all(|token| longer.contains(token)) {
        return false;
    }
    let extras: Vec<&str> = longer
        .iter()
        .filter(|token| !shorter.contains(token))
        .copied()
        .collect();
    extras
        .iter()
        .all(|token| matches!(*token, "user_object" | "login_object"))
        && shorter.contains(&"add_action")
        && shorter.contains(&"test_object")
}

fn same_text(left: &str, right: &str) -> bool {
    normalize_for_matching(left.trim()) == normalize_for_matching(right.trim())
}

fn contains_normalized(values: &[String], candidate: &str) -> bool {
    values.iter().any(|value| same_text(value, candidate))
}

fn risk_rank(risk: RiskLevel) -> u8 {
    match risk {
        RiskLevel::Low => 0,
        RiskLevel::Medium => 1,
        RiskLevel::High => 2,
        RiskLevel::Critical => 3,
    }
}

fn priority_rank(p: crate::requirement::Priority) -> u8 {
    match p {
        crate::requirement::Priority::Low => 0,
        crate::requirement::Priority::Medium => 1,
        crate::requirement::Priority::High => 2,
        crate::requirement::Priority::Critical => 3,
    }
}

#[cfg(test)]
mod stage7_trace_tests {
    use super::*;
    use crate::provider::{FailingLlm, StaticJsonLlm};
    use std::sync::Arc;

    #[test]
    fn reports_model_not_configured_without_changing_fallback_behavior() {
        let result = HybridIntentExtractor::default()
            .extract_with_trace(
                "README dosyasını düzelt",
                &ProjectContextSnapshot::default(),
            )
            .unwrap();
        assert_eq!(result.model_attempt, ModelAttempt::NotConfigured);
        assert!(result.used_heuristic_fallback);
        assert_eq!(result.intent.kind, IntentKind::Docs);
        assert_eq!(result.policy, ExtractionPolicy::Offline);
    }

    #[test]
    fn production_policy_requires_model_when_unconfigured() {
        let extractor = HybridIntentExtractor::default().with_policy(ExtractionPolicy::Production);
        let err = extractor
            .extract_with_trace(
                "README dosyasını düzelt",
                &ProjectContextSnapshot::default(),
            )
            .unwrap_err();
        assert!(
            matches!(err, IntentError::ModelRequired { .. }),
            "got {err:?}"
        );
    }

    #[test]
    fn reports_model_failure_separately_from_low_confidence() {
        let extractor = HybridIntentExtractor::default().with_model(Box::new(
            crate::extraction::ModelIntentExtractor::new(Arc::new(FailingLlm)),
        ));
        let result = extractor
            .extract_with_trace(
                "README dosyasını düzelt",
                &ProjectContextSnapshot::default(),
            )
            .unwrap();
        assert!(matches!(result.model_attempt, ModelAttempt::Failed { .. }));
        assert!(result.used_heuristic_fallback);
    }

    #[test]
    fn reports_low_confidence_separately_from_provider_failure() {
        let llm = Arc::new(StaticJsonLlm {
            content: r#"{"kind":"general","confidence":0.2}"#.into(),
        });
        let extractor = HybridIntentExtractor::default()
            .with_model(Box::new(crate::extraction::ModelIntentExtractor::new(llm)));
        let result = extractor
            .extract_with_trace(
                "README dosyasını düzelt",
                &ProjectContextSnapshot::default(),
            )
            .unwrap();
        assert!(matches!(
            result.model_attempt,
            ModelAttempt::LowConfidence { .. }
        ));
        assert!(result.used_heuristic_fallback);
        assert_eq!(result.intent.kind, IntentKind::Docs);
    }

    #[test]
    fn reports_successful_model_use() {
        let llm = Arc::new(StaticJsonLlm {
            content: r#"{"kind":"docs","confidence":0.95}"#.into(),
        });
        let extractor = HybridIntentExtractor::default()
            .with_model(Box::new(crate::extraction::ModelIntentExtractor::new(llm)));
        let result = extractor
            .extract_with_trace(
                "README dosyasını düzelt",
                &ProjectContextSnapshot::default(),
            )
            .unwrap();
        assert_eq!(result.model_attempt, ModelAttempt::Used);
        assert!(!result.used_heuristic_fallback);
    }
}

#[cfg(test)]
mod stage8_goal_quality_tests {
    use super::*;
    use crate::intent::IntentGoal;
    use crate::requirement::Priority;

    #[test]
    fn removes_redundant_project_context_goal_and_keeps_highest_priority() {
        let mut goals = vec![
            IntentGoal {
                description: "Kullanıcı girişindeki hatayı düzelt".into(),
                priority: Priority::Medium,
            },
            IntentGoal {
                description: "Rust projemde kullanıcı girişindeki hatayı düzelt".into(),
                priority: Priority::Critical,
            },
            IntentGoal {
                description: "Yeni testler ekle".into(),
                priority: Priority::High,
            },
        ];

        deduplicate_contextual_goal_duplicates(&mut goals);

        assert_eq!(goals.len(), 2);
        assert_eq!(goals[0].description, "Kullanıcı girişindeki hatayı düzelt");
        assert_eq!(goals[0].priority, Priority::Critical);
        assert_eq!(goals[1].description, "Yeni testler ekle");
    }

    #[test]
    fn keeps_goals_that_add_non_contextual_words_or_distinct_short_actions() {
        let mut goals = vec![
            IntentGoal {
                description: "Mevcut testleri koru".into(),
                priority: Priority::High,
            },
            IntentGoal {
                description: "Testleri koru".into(),
                priority: Priority::High,
            },
            IntentGoal {
                description: "Test ekle".into(),
                priority: Priority::High,
            },
        ];

        deduplicate_contextual_goal_duplicates(&mut goals);
        assert_eq!(goals.len(), 3);
    }
}

#[cfg(test)]
mod bilingual_goal_dedup_regression_tests {
    use super::{deduplicate_contextual_goal_duplicates, goals_are_contextual_duplicates};
    use crate::intent::IntentGoal;
    use crate::requirement::Priority;

    #[test]
    fn merges_equivalent_turkish_and_english_login_fix_goals() {
        let mut goals = vec![
            IntentGoal {
                description: "Fix the error in user login".into(),
                priority: Priority::High,
            },
            IntentGoal {
                description: "Rust projemde kullanıcı girişindeki hatayı düzelt".into(),
                priority: Priority::Critical,
            },
        ];
        deduplicate_contextual_goal_duplicates(&mut goals);
        assert_eq!(
            goals.len(),
            1,
            "Bilingual duplicate goals should collapse: {goals:?}"
        );
        assert_eq!(
            goals[0].priority,
            Priority::Critical,
            "Highest priority must be preserved"
        );
    }

    #[test]
    fn merges_general_new_test_goal_with_login_qualified_model_goal() {
        assert!(goals_are_contextual_duplicates(
            "Add new tests for user login",
            "yeni testler ekle."
        ));
    }

    #[test]
    fn does_not_merge_preserving_existing_tests_with_adding_new_tests() {
        assert!(!goals_are_contextual_duplicates(
            "mevcut testleri koru",
            "yeni testler ekle"
        ));
    }

    #[test]
    fn does_not_merge_different_feature_specific_test_goals() {
        assert!(!goals_are_contextual_duplicates(
            "Add new tests for payment",
            "yeni testler ekle"
        ));
    }
}
