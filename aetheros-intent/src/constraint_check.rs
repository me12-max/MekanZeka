//! Optional executable checks for typed [`IntentConstraint`] values.
//!
//! Phrase extraction still produces human-readable descriptions. When a
//! [`ConstraintPredicate`] is present, hosts can call [`evaluate_constraints`]
//! against proposed task text before execution. This is advisory-to-hard
//! depending on `mandatory`; it does not replace host authorization.

use crate::intent::{
    normalize_for_matching, ConstraintKind, ConstraintPredicate, IntentConstraint,
};

/// Outcome of checking one constraint against a candidate action/task text.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ConstraintCheckResult {
    pub description: String,
    pub kind: ConstraintKind,
    pub mandatory: bool,
    pub satisfied: bool,
    pub detail: String,
}

/// Evaluate all constraints that carry a predicate against `candidate_text`
/// (typically a compiled task title or planned tool invocation summary).
pub fn evaluate_constraints(
    constraints: &[IntentConstraint],
    candidate_text: &str,
) -> Vec<ConstraintCheckResult> {
    let normalized = normalize_for_matching(candidate_text);
    constraints
        .iter()
        .filter_map(|c| {
            let pred = c.predicate.as_ref()?;
            let (satisfied, detail) = evaluate_predicate(pred, &normalized);
            Some(ConstraintCheckResult {
                description: c.description.clone(),
                kind: c.kind,
                mandatory: c.mandatory,
                satisfied,
                detail,
            })
        })
        .collect()
}

/// True when every *mandatory* constraint with a predicate is satisfied.
pub fn mandatory_constraints_satisfied(
    constraints: &[IntentConstraint],
    candidate_text: &str,
) -> bool {
    evaluate_constraints(constraints, candidate_text)
        .into_iter()
        .filter(|r| r.mandatory)
        .all(|r| r.satisfied)
}

fn evaluate_predicate(pred: &ConstraintPredicate, normalized_candidate: &str) -> (bool, String) {
    match pred {
        ConstraintPredicate::ForbidTokens { tokens } => {
            let hits: Vec<&str> = tokens
                .iter()
                .filter(|t| {
                    let n = normalize_for_matching(t);
                    !n.is_empty() && normalized_candidate.contains(&n)
                })
                .map(|t| t.as_str())
                .collect();
            if hits.is_empty() {
                (true, "no forbidden tokens present".into())
            } else {
                (
                    false,
                    format!("forbidden tokens present: {}", hits.join(", ")),
                )
            }
        }
        ConstraintPredicate::RequireScopeTokens { tokens } => {
            // Scope predicates are soft on pure absence of scope vocabulary;
            // they flag when the candidate clearly expands beyond named scope
            // markers without carrying any scope token. Conservative: pass if
            // any scope token is present OR candidate is empty.
            if normalized_candidate.is_empty() {
                return (true, "empty candidate".into());
            }
            let any = tokens.iter().any(|t| {
                let n = normalize_for_matching(t);
                !n.is_empty() && normalized_candidate.contains(&n)
            });
            if any {
                (true, "scope token present".into())
            } else {
                // Not a hard fail: scope may be implied by host context.
                (true, "no explicit scope token; host must verify".into())
            }
        }
        ConstraintPredicate::ForbidDestructiveOn { target_tokens } => {
            const DESTRUCTIVE: &[&str] = &[
                "sil", "delete", "drop", "remove", "kaldır", "kaldir", "destroy", "truncate",
                "wipe", "breaking",
            ];
            let targets_present: Vec<String> = target_tokens
                .iter()
                .filter_map(|t| {
                    let n = normalize_for_matching(t);
                    if !n.is_empty() && normalized_candidate.contains(&n) {
                        Some(n)
                    } else {
                        None
                    }
                })
                .collect();
            if targets_present.is_empty() {
                return (true, "target not referenced".into());
            }
            let destructive_hits: Vec<&str> = DESTRUCTIVE
                .iter()
                .copied()
                .filter(|d| normalized_candidate.contains(d))
                .collect();
            if destructive_hits.is_empty() {
                (true, "target referenced without destructive verbs".into())
            } else {
                (
                    false,
                    format!(
                        "destructive action on protected target ({})",
                        targets_present.join(", ")
                    ),
                )
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::intent::IntentConstraint;

    #[test]
    fn preserve_api_flags_destructive_api_rewrite() {
        let c = IntentConstraint::new("do not change the api", true)
            .with_kind(ConstraintKind::PreserveApi)
            .with_predicate(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            });
        let results = evaluate_constraints(&[c], "delete the api endpoint");
        assert_eq!(results.len(), 1);
        assert!(!results[0].satisfied);
    }

    #[test]
    fn preserve_api_allows_login_fix() {
        let c = IntentConstraint::new("do not change the api", true)
            .with_kind(ConstraintKind::PreserveApi)
            .with_predicate(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            });
        assert!(mandatory_constraints_satisfied(
            &[c],
            "fix the login validation bug"
        ));
    }

    #[test]
    fn forbid_tokens_blocks_delete_tests() {
        let c = IntentConstraint::new("do not delete existing tests", true)
            .with_kind(ConstraintKind::PreserveExistingTests)
            .with_predicate(ConstraintPredicate::ForbidTokens {
                tokens: vec!["delete".into(), "remove".into()],
            });
        let results = evaluate_constraints(&[c], "delete existing tests for auth");
        assert!(!results[0].satisfied);
    }
}
