//! Host execution feedback → intent/requirement revision signals.
//!
//! The forward pipeline is one-shot: NL → plan contract. When a host runs
//! compiled tasks and something fails (tool error, constraint violation at
//! runtime, user rejection), it can post an [`ExecutionFeedback`] and receive
//! a deterministic [`RevisionProposal`] without re-invoking an LLM.
//!
//! This module does **not** execute tools. It only suggests how to tighten
//! goals, constraints, or clarifying questions for a subsequent pipeline pass.

use crate::intent::{
    normalize_for_matching, ConstraintKind, ConstraintPredicate, IntentConstraint, IntentGoal,
    UserIntent,
};
use crate::requirement::Priority;
use serde::{Deserialize, Serialize};
use uuid::Uuid;

/// Why the host reported failure for a planned unit of work.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum FailureKind {
    /// Tool or command returned a non-zero / exception result.
    ToolError,
    /// Host-side constraint checker rejected the action.
    ConstraintViolation,
    /// User explicitly rejected the proposed step.
    UserRejected,
    /// Missing file, symbol, or project context.
    MissingContext,
    /// Ambiguous target; host could not choose among candidates.
    AmbiguousTarget,
    /// Other / unclassified.
    Other,
}

/// One failure event from the host runtime.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ExecutionFeedback {
    /// Optional correlation with a prior plan / contract id.
    #[serde(default)]
    pub plan_id: Option<Uuid>,
    /// Task id from the compiled graph when known.
    #[serde(default)]
    pub task_id: Option<Uuid>,
    pub failure_kind: FailureKind,
    /// Human-readable host message (error text, rejection reason).
    pub message: String,
    /// Optional task title / action text that failed.
    #[serde(default)]
    pub failed_action: Option<String>,
    /// Optional tokens the host believes should be forbidden going forward.
    #[serde(default)]
    pub forbid_tokens: Vec<String>,
}

/// Deterministic revision advice for a subsequent `IntentPipeline` run.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RevisionProposal {
    /// Goals to add or emphasise on the next pass.
    pub additional_goals: Vec<IntentGoal>,
    /// Constraints derived from the failure (typed when possible).
    pub additional_constraints: Vec<IntentConstraint>,
    /// Questions the host should surface to the user before retrying.
    pub clarifying_questions: Vec<String>,
    /// Free-text notes for logs / UI.
    pub notes: Vec<String>,
    /// Whether the original intent should be considered still valid.
    pub intent_still_valid: bool,
}

/// Build a revision proposal from host feedback and the last known intent.
///
/// Pure function: no I/O, no LLM. Conservative — prefers adding constraints
/// and questions over rewriting the user's original goals.
pub fn propose_revision(intent: &UserIntent, feedback: &ExecutionFeedback) -> RevisionProposal {
    let mut additional_constraints = Vec::new();
    let mut additional_goals = Vec::new();
    let mut clarifying_questions = Vec::new();
    let mut notes = Vec::new();
    let mut intent_still_valid = true;

    let msg = normalize_for_matching(&feedback.message);
    let action = feedback
        .failed_action
        .as_deref()
        .map(normalize_for_matching)
        .unwrap_or_default();

    match feedback.failure_kind {
        FailureKind::ConstraintViolation => {
            let tokens = if feedback.forbid_tokens.is_empty() {
                extract_sensitive_tokens(&msg, &action)
            } else {
                feedback.forbid_tokens.clone()
            };
            if !tokens.is_empty() {
                additional_constraints.push(
                    IntentConstraint::new(
                        format!("host constraint: avoid {}", tokens.join(", ")),
                        true,
                    )
                    .with_kind(classify_tokens(&tokens))
                    .with_predicate(ConstraintPredicate::ForbidTokens {
                        tokens: tokens.clone(),
                    }),
                );
            }
            notes.push("runtime constraint violation recorded".into());
            clarifying_questions.push(format!(
                "Önceki adım kısıt ihlali nedeniyle durdu: {}. Nasıl ilerleyelim?",
                feedback.message
            ));
        }
        FailureKind::UserRejected => {
            intent_still_valid = false;
            clarifying_questions.push(format!(
                "Önerilen adım reddedildi: {}. Ne yapmamı istersiniz?",
                feedback.message
            ));
            notes.push("user rejection — intent may need restatement".into());
        }
        FailureKind::MissingContext => {
            clarifying_questions.push(format!(
                "Eksik bağlam: {}. Hangi dosya, sembol veya ortam bilgisini eklemeliyim?",
                feedback.message
            ));
            notes.push("missing context gate".into());
        }
        FailureKind::AmbiguousTarget => {
            clarifying_questions.push(format!(
                "Hedef belirsiz: {}. Hangi dosya veya sembol kastediliyor?",
                feedback.message
            ));
            notes.push("ambiguous target".into());
        }
        FailureKind::ToolError => {
            notes.push(format!("tool error: {}", feedback.message));
            // Soft goal: investigate / fix the tool failure surface if mentioned.
            if !action.is_empty() {
                additional_goals.push(IntentGoal {
                    description: format!("resolve failure in: {action}"),
                    priority: Priority::High,
                });
            }
            clarifying_questions.push(
                "Araç hatası oluştu. Aynı adımı yeniden deneyeyim mi, yoksa planı değiştireyim mi?"
                    .into(),
            );
        }
        FailureKind::Other => {
            notes.push(format!("other feedback: {}", feedback.message));
            clarifying_questions.push(format!(
                "Çalışma sırasında sorun bildirildi: {}",
                feedback.message
            ));
        }
    }

    // Always merge explicit forbid tokens from host.
    if !feedback.forbid_tokens.is_empty()
        && !additional_constraints
            .iter()
            .any(|c| !matches!(c.kind, ConstraintKind::Custom))
    {
        // If we already added a typed constraint above, still ensure tokens are present.
        let existing_forbid = additional_constraints
            .iter()
            .any(|c| matches!(c.predicate, Some(ConstraintPredicate::ForbidTokens { .. })));
        if !existing_forbid {
            additional_constraints.push(
                IntentConstraint::new(
                    format!(
                        "forbid tokens from host: {}",
                        feedback.forbid_tokens.join(", ")
                    ),
                    true,
                )
                .with_kind(classify_tokens(&feedback.forbid_tokens))
                .with_predicate(ConstraintPredicate::ForbidTokens {
                    tokens: feedback.forbid_tokens.clone(),
                }),
            );
        }
    }

    // De-dup constraints against intent's existing descriptions.
    additional_constraints.retain(|c| {
        !intent.analysis.constraints.iter().any(|existing| {
            normalize_for_matching(&existing.description) == normalize_for_matching(&c.description)
        })
    });

    RevisionProposal {
        additional_goals,
        additional_constraints,
        clarifying_questions,
        notes,
        intent_still_valid,
    }
}

/// Apply a revision proposal onto a cloned intent (goals + constraints only).
pub fn apply_revision(intent: &UserIntent, proposal: &RevisionProposal) -> UserIntent {
    let mut next = intent.clone();
    for g in &proposal.additional_goals {
        let already = next.analysis.goals.iter().any(|existing| {
            normalize_for_matching(&existing.description) == normalize_for_matching(&g.description)
        });
        if !already {
            next.analysis.goals.push(g.clone());
        }
    }
    for c in &proposal.additional_constraints {
        let already = next.analysis.constraints.iter().any(|existing| {
            normalize_for_matching(&existing.description) == normalize_for_matching(&c.description)
        });
        if !already {
            next.analysis.constraints.push(c.clone());
        }
    }
    for q in &proposal.clarifying_questions {
        if !next.analysis.unknowns.iter().any(|u| u == q) {
            next.analysis.unknowns.push(q.clone());
        }
    }
    next
}

fn extract_sensitive_tokens(msg: &str, action: &str) -> Vec<String> {
    const CANDIDATES: &[&str] = &[
        "api",
        "database",
        "veritaban",
        "migration",
        "schema",
        "test",
        "architecture",
        "mimari",
    ];
    let blob = format!("{msg} {action}");
    CANDIDATES
        .iter()
        .filter(|t| blob.contains(*t))
        .map(|t| (*t).to_string())
        .collect()
}

fn classify_tokens(tokens: &[String]) -> ConstraintKind {
    let joined = tokens
        .iter()
        .map(|t| normalize_for_matching(t))
        .collect::<Vec<_>>()
        .join(" ");
    if joined.contains("api") {
        ConstraintKind::PreserveApi
    } else if joined.contains("test") {
        ConstraintKind::PreserveExistingTests
    } else if joined.contains("database")
        || joined.contains("veritaban")
        || joined.contains("migration")
        || joined.contains("schema")
    {
        ConstraintKind::NoDatabaseTouch
    } else if joined.contains("architecture") || joined.contains("mimari") {
        ConstraintKind::PreserveArchitecture
    } else {
        ConstraintKind::Custom
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::intent::{IntentKind, UserIntent};

    fn sample_intent() -> UserIntent {
        UserIntent::new("fix login", IntentKind::Bugfix, 0.9)
    }

    #[test]
    fn constraint_violation_adds_forbid_tokens() {
        let intent = sample_intent();
        let fb = ExecutionFeedback {
            plan_id: None,
            task_id: None,
            failure_kind: FailureKind::ConstraintViolation,
            message: "refused to modify api surface".into(),
            failed_action: Some("rewrite public api".into()),
            forbid_tokens: vec!["api".into()],
        };
        let proposal = propose_revision(&intent, &fb);
        assert!(!proposal.additional_constraints.is_empty());
        assert!(proposal
            .additional_constraints
            .iter()
            .any(|c| c.kind == ConstraintKind::PreserveApi));
        let applied = apply_revision(&intent, &proposal);
        assert!(!applied.analysis.constraints.is_empty());
    }

    #[test]
    fn user_rejection_marks_intent_invalid() {
        let intent = sample_intent();
        let fb = ExecutionFeedback {
            plan_id: None,
            task_id: None,
            failure_kind: FailureKind::UserRejected,
            message: "do not touch auth".into(),
            failed_action: None,
            forbid_tokens: vec![],
        };
        let proposal = propose_revision(&intent, &fb);
        assert!(!proposal.intent_still_valid);
        assert!(!proposal.clarifying_questions.is_empty());
    }
}
