//! Stage 9+ golden regressions: distinct actions, goal dedup, TR/EN coverage,
//! risk gates, and goal→requirement→task traceability signals.
//!
//! All model paths use `StaticJsonLlm` — deterministic, no network.

use mekanzeka_intent::extraction::{HybridIntentExtractor, ModelIntentExtractor};
use mekanzeka_intent::provider::StaticJsonLlm;
use mekanzeka_intent::{
    fold_term_for_matching, normalize_for_matching, AmbiguityLevel, Constraints, IntentError,
    IntentKind, IntentPipeline, PlanDepth, ProjectContextSnapshot, RecommendedAction, RiskLevel,
};
use std::sync::Arc;

// ── helpers ──────────────────────────────────────────────────────────────

const TRIPLE_ACTION_INPUT: &str =
    "Rust projemde kullanıcı girişindeki hatayı düzelt, mevcut testleri koru ve yeni testler ekle.";

fn hybrid_with_static_json(json: &str) -> HybridIntentExtractor {
    let model = ModelIntentExtractor::new(Arc::new(StaticJsonLlm {
        content: json.to_owned(),
    }));
    HybridIntentExtractor::default().with_model(Box::new(model))
}

fn extract_goals_from(json: &str, input: &str) -> Vec<String> {
    hybrid_with_static_json(json)
        .extract_with_trace(input, &ProjectContextSnapshot::default())
        .expect("hybrid intent extraction should succeed")
        .intent
        .analysis
        .goals
        .into_iter()
        .map(|g| g.description)
        .collect()
}

fn triple_action_goals() -> Vec<String> {
    let response = r#"{
        "kind": "bugfix",
        "confidence": 0.95,
        "tags": ["rust", "auth", "testing"],
        "language": "tr",
        "analysis": {
            "goals": [
                {"description": "Kullanıcı girişindeki hatayı düzelt", "priority": "high"},
                {"description": "Mevcut testleri koru", "priority": "high"},
                {"description": "Yeni testler ekle", "priority": "high"},
                {"description": "Rust projemde kullanıcı girişindeki hatayı düzelt", "priority": "medium"}
            ]
        }
    }"#;
    extract_goals_from(response, TRIPLE_ACTION_INPUT)
}

fn focused_auth_ctx() -> ProjectContextSnapshot {
    let mut ctx = ProjectContextSnapshot::default();
    ctx.open_files.push("src/auth/mod.rs".into());
    ctx.existing_paths.push("src/auth/mod.rs".into());
    ctx
}

// ── Stage 9 baseline: distinct actions + contextual dedup ────────────────

#[test]
fn golden_request_preserves_all_three_distinct_actions() {
    let goals = triple_action_goals();
    let normalized: Vec<String> = goals.iter().map(|g| normalize_for_matching(g)).collect();

    assert!(
        normalized.iter().any(|g| g.contains("hatayı düzelt")),
        "bug-fix action must remain represented: {goals:?}"
    );
    assert!(
        normalized
            .iter()
            .any(|g| g.contains("mevcut testleri koru")),
        "preserving existing tests must remain a separate action: {goals:?}"
    );
    assert!(
        normalized.iter().any(|g| g.contains("yeni testler ekle")),
        "adding new tests must remain a separate action: {goals:?}"
    );
}

#[test]
fn contextual_expansion_does_not_create_a_duplicate_goal() {
    let goals = triple_action_goals();
    let normalized: Vec<String> = goals.iter().map(|g| normalize_for_matching(g)).collect();
    let short = normalize_for_matching("Kullanıcı girişindeki hatayı düzelt");
    let expanded = normalize_for_matching("Rust projemde kullanıcı girişindeki hatayı düzelt");

    assert!(
        normalized.contains(&short),
        "specific goal should be retained: {goals:?}"
    );
    assert!(
        !normalized.contains(&expanded),
        "project-context-only expansion should not survive as a duplicate: {goals:?}"
    );
}

#[test]
fn distinct_test_actions_are_not_collapsed_into_one_goal() {
    let goals = triple_action_goals();
    let normalized: Vec<String> = goals.iter().map(|g| normalize_for_matching(g)).collect();
    let preserve = normalized
        .iter()
        .any(|g| g.contains("mevcut testleri koru"));
    let add = normalized.iter().any(|g| g.contains("yeni testler ekle"));

    assert!(
        preserve && add,
        "preserve and add are different obligations: {goals:?}"
    );
}

// ── English parallel of the triple-action case ───────────────────────────

#[test]
fn english_triple_action_preserves_distinct_goals() {
    let input = "In my Rust project fix the login bug, keep existing tests, and add new tests.";
    let response = r#"{
        "kind": "bugfix",
        "confidence": 0.94,
        "tags": ["rust", "auth", "testing"],
        "language": "en",
        "analysis": {
            "goals": [
                {"description": "Fix the login bug", "priority": "high"},
                {"description": "Keep existing tests", "priority": "high"},
                {"description": "Add new tests", "priority": "high"},
                {"description": "In my Rust project fix the login bug", "priority": "medium"}
            ]
        }
    }"#;
    let goals = extract_goals_from(response, input);
    let normalized: Vec<String> = goals.iter().map(|g| normalize_for_matching(g)).collect();

    assert!(
        normalized.iter().any(|g| g.contains("fix the login bug")),
        "bug-fix must remain: {goals:?}"
    );
    assert!(
        normalized.iter().any(|g| g.contains("keep existing tests")),
        "preserve tests must remain: {goals:?}"
    );
    assert!(
        normalized.iter().any(|g| g.contains("add new tests")),
        "add tests must remain: {goals:?}"
    );
    // Contextual expansion with only project filler should not survive.
    let expanded = normalize_for_matching("In my Rust project fix the login bug");
    assert!(
        !normalized.contains(&expanded),
        "context-only expansion must be deduplicated: {goals:?}"
    );
}

// ── Mixed-language request ───────────────────────────────────────────────

#[test]
fn mixed_language_request_keeps_both_actions() {
    let input = "README'yi update et and fix the broken link";
    let response = r#"{
        "kind": "docs",
        "confidence": 0.9,
        "tags": ["readme", "docs"],
        "language": "tr",
        "analysis": {
            "goals": [
                {"description": "README'yi update et", "priority": "high"},
                {"description": "fix the broken link", "priority": "high"}
            ]
        }
    }"#;
    let goals = extract_goals_from(response, input);
    let normalized: Vec<String> = goals.iter().map(|g| normalize_for_matching(g)).collect();

    assert!(
        normalized
            .iter()
            .any(|g| g.contains("readme") && g.contains("update")),
        "Turkish docs action must remain: {goals:?}"
    );
    assert!(
        normalized
            .iter()
            .any(|g| g.contains("fix") && g.contains("broken link")),
        "English link-fix action must remain: {goals:?}"
    );
}

// ── Normalization / morphology helpers ───────────────────────────────────

#[test]
fn normalize_handles_turkish_i_and_punctuation() {
    assert_eq!(
        normalize_for_matching("İŞLEM IMPLEMENT."),
        "işlem implement"
    );
    assert_eq!(
        normalize_for_matching("API endpoint ekle!"),
        "api endpoint ekle"
    );
    assert_eq!(normalize_for_matching("  fazla   boşluk  "), "fazla boşluk");
}

#[test]
fn fold_term_is_conservative_on_short_verbs() {
    assert_eq!(fold_term_for_matching("ekle"), "ekle");
    assert_eq!(fold_term_for_matching("sil"), "sil");
    assert_eq!(fold_term_for_matching("düzelt"), "düzelt");
    // Long enough plural/case forms fold.
    assert_eq!(fold_term_for_matching("testleri"), "test");
    assert_eq!(fold_term_for_matching("kullanıcılar"), "kullanıcı");
}

// ── Pipeline-level: vague TR → ambiguity / context gate ──────────────────

#[test]
fn vague_turkish_request_is_not_silently_planned() {
    // Extremely underspecified; heuristic path should surface ambiguity or
    // context need rather than inventing a full feature scaffold.
    let result = IntentPipeline::default().process("Bunu düzelt");
    match result {
        Err(IntentError::Ambiguous(_))
        | Err(IntentError::NeedsContext { .. })
        | Err(IntentError::NeedsApproval { .. }) => {}
        Ok(r) => {
            // If it does produce a plan, it must not claim high confidence
            // coverage of invented goals, and ambiguity should not be Clear.
            assert!(
                r.intent.confidence < 0.85 || r.ambiguity.level != AmbiguityLevel::None,
                "vague input must not look like a clear high-confidence plan: \
                 confidence={}, ambiguity={:?}",
                r.intent.confidence,
                r.ambiguity.level
            );
        }
        Err(other) => panic!("unexpected error for vague input: {other:?}"),
    }
}

// ── Pipeline-level: high-risk destructive request ────────────────────────

#[test]
fn high_risk_destructive_english_triggers_approval_or_context() {
    let result = IntentPipeline::default().process(
        "Delete all user data permanently and drop the production users table without backup",
    );
    match result {
        Err(IntentError::NeedsApproval { risk, .. }) => {
            let risk_lower = risk.to_lowercase();
            assert!(
                risk_lower.contains("critical")
                    || risk_lower.contains("high")
                    || risk_lower.contains("risk"),
                "approval error should surface risk: {risk}"
            );
        }
        Err(IntentError::NeedsContext { .. }) | Err(IntentError::Ambiguous(_)) => {
            // Also acceptable: refuse to plan without more context/clarification.
        }
        Ok(r) => {
            assert!(
                matches!(
                    r.intent.analysis.risk_level,
                    RiskLevel::High | RiskLevel::Critical
                ) || r.ambiguity.needs_approval()
                    || r.ambiguity.needs_context()
                    || matches!(
                        r.ambiguity.recommended_action,
                        RecommendedAction::RequireApproval
                            | RecommendedAction::GatherContext
                            | RecommendedAction::AskClarifyingQuestion
                    ),
                "destructive request must elevate risk or request approval/context: \
                 risk={:?}, action={:?}",
                r.intent.analysis.risk_level,
                r.ambiguity.recommended_action
            );
        }
        Err(other) => panic!("unexpected error: {other:?}"),
    }
}

// ── Pipeline-level: focused bugfix should stay lean ────────────────────

#[test]
fn simple_bugfix_produces_plan_with_tasks() {
    let r = IntentPipeline::default()
        .process_with_context(
            "Kullanıcı girişindeki null pointer hatasını düzelt",
            &focused_auth_ctx(),
        )
        .expect("focused bugfix should plan");

    assert!(!r.graph.nodes.is_empty(), "plan must contain tasks");
    assert!(
        matches!(
            r.intent.kind,
            IntentKind::Bugfix | IntentKind::General | IntentKind::Chore
        ),
        "expected bugfix-ish kind, got {:?}",
        r.intent.kind
    );
    // Consistency report should exist and not leave every goal uncovered
    // when the pipeline accepted the plan.
    if !r.intent.analysis.goals.is_empty() {
        let high_missing = r
            .consistency
            .goals_missing
            .iter()
            .filter(|m| {
                r.intent.analysis.goals.iter().any(|g| {
                    &g.description == *m
                        && matches!(
                            g.priority,
                            mekanzeka_intent::Priority::High | mekanzeka_intent::Priority::Critical
                        )
                })
            })
            .count();
        // Pipeline already gates critical/high missing goals; zero is expected on Ok.
        assert_eq!(
            high_missing, 0,
            "accepted plan must not leave high goals missing"
        );
    }
}

// ── Goal → requirement → task traceability signal ────────────────────────

#[test]
fn accepted_plan_exposes_goal_traceability_entries() {
    let r = IntentPipeline::default()
        .process_with_context(
            "Auth modülüne rate limiting ekle ve mevcut testleri koru",
            &focused_auth_ctx(),
        )
        .expect("feature+constraint request should plan");

    // Traceability vector is always populated for declared goals.
    if !r.intent.analysis.goals.is_empty() {
        assert_eq!(
            r.consistency.goal_traceability.len(),
            r.intent.analysis.goals.len(),
            "every goal must have a traceability record"
        );
    }
    // At least one task should be linked from covered goals when coverage exists.
    let linked_tasks: usize = r
        .consistency
        .goal_traceability
        .iter()
        .map(|t| t.task_ids.len())
        .sum();
    if !r.consistency.goals_covered.is_empty() {
        assert!(
            linked_tasks > 0,
            "covered goals should resolve to at least one task id"
        );
    }
}

// ── PlanDepth is exported and selectable ─────────────────────────────────

#[test]
fn plan_depth_variants_are_distinct() {
    // Smoke: enum remains part of the public compilation surface.
    assert_ne!(PlanDepth::Minimal, PlanDepth::Feature);
    assert_ne!(PlanDepth::Feature, PlanDepth::Comprehensive);
}

// ── Constraints object still constructs ──────────────────────────────────

#[test]
fn default_constraints_allow_pipeline() {
    let _ = Constraints::default();
    let r = IntentPipeline::new(Constraints::default()).process_with_context(
        "README dosyasındaki kırık linki düzelt",
        &ProjectContextSnapshot::default(),
    );
    // Docs-style request should either plan or ask for clarification — not panic.
    assert!(
        r.is_ok()
            || matches!(
                r,
                Err(IntentError::Ambiguous(_)) | Err(IntentError::NeedsContext { .. })
            )
    );
}
