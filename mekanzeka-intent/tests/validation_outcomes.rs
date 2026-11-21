use chrono::{Duration, Utc};
use mekanzeka_intent::{
    assess_plan_validation, AcceptanceCriterionTraceability, AcceptanceTraceabilityStatus,
    PlanValidationStatus, ValidationAttempt, ValidationAttemptStatus, ValidationStatus,
    VerificationMethod,
};
use uuid::Uuid;

fn criterion(
    method: Option<VerificationMethod>,
    status: AcceptanceTraceabilityStatus,
) -> AcceptanceCriterionTraceability {
    AcceptanceCriterionTraceability {
        criterion_id: Uuid::new_v4(),
        criterion: "Regresyon testi başarılı olmalı".into(),
        verification_method: method,
        task_ids: if status == AcceptanceTraceabilityStatus::Unlinked {
            vec![]
        } else {
            vec![Uuid::new_v4()]
        },
        status,
    }
}

fn attempt(
    id: Uuid,
    method: VerificationMethod,
    status: ValidationAttemptStatus,
) -> ValidationAttempt {
    ValidationAttempt::new(id, method, status)
}

#[test]
fn no_attempt_means_not_run_and_plan_incomplete() {
    let criteria = vec![criterion(
        Some(VerificationMethod::Test),
        AcceptanceTraceabilityStatus::LinkedWithVerificationMethod,
    )];
    let report = assess_plan_validation(&criteria, &[]);
    assert_eq!(report.criteria[0].status, ValidationStatus::NotRun);
    assert_eq!(report.status, PlanValidationStatus::Incomplete);
    assert!(!report.can_mark_complete);
}

#[test]
fn all_latest_attempts_pass_before_plan_can_complete() {
    let c = criterion(
        Some(VerificationMethod::Test),
        AcceptanceTraceabilityStatus::LinkedWithVerificationMethod,
    );
    let attempts = vec![attempt(
        c.criterion_id,
        VerificationMethod::Test,
        ValidationAttemptStatus::Passed,
    )];
    let report = assess_plan_validation(&[c], &attempts);
    assert_eq!(report.status, PlanValidationStatus::Complete);
    assert!(report.can_mark_complete);
}

#[test]
fn latest_failure_overrides_an_older_pass() {
    let c = criterion(
        Some(VerificationMethod::Test),
        AcceptanceTraceabilityStatus::LinkedWithVerificationMethod,
    );
    let mut passed = attempt(
        c.criterion_id,
        VerificationMethod::Test,
        ValidationAttemptStatus::Passed,
    );
    passed.started_at = Utc::now() - Duration::minutes(1);
    let failed = attempt(
        c.criterion_id,
        VerificationMethod::Test,
        ValidationAttemptStatus::Failed,
    );
    let report = assess_plan_validation(&[c], &[passed, failed]);
    assert_eq!(report.status, PlanValidationStatus::Failed);
    assert!(!report.can_mark_complete);
}

#[test]
fn blocked_attempt_blocks_completion() {
    let c = criterion(
        Some(VerificationMethod::StaticCheck),
        AcceptanceTraceabilityStatus::LinkedWithVerificationMethod,
    );
    let attempts = vec![attempt(
        c.criterion_id,
        VerificationMethod::StaticCheck,
        ValidationAttemptStatus::Blocked,
    )];
    let report = assess_plan_validation(&[c], &attempts);
    assert_eq!(report.criteria[0].status, ValidationStatus::Blocked);
    assert_eq!(report.status, PlanValidationStatus::Blocked);
}

#[test]
fn missing_method_cannot_be_marked_passed() {
    let c = criterion(
        None,
        AcceptanceTraceabilityStatus::LinkedWithoutVerificationMethod,
    );
    let attempts = vec![attempt(
        c.criterion_id,
        VerificationMethod::Test,
        ValidationAttemptStatus::Passed,
    )];
    let report = assess_plan_validation(&[c], &attempts);
    assert_eq!(report.criteria[0].status, ValidationStatus::NotRun);
    assert_eq!(report.status, PlanValidationStatus::Incomplete);
    assert!(!report.can_mark_complete);
}

#[test]
fn mismatched_method_is_blocked() {
    let c = criterion(
        Some(VerificationMethod::Test),
        AcceptanceTraceabilityStatus::LinkedWithVerificationMethod,
    );
    let attempts = vec![attempt(
        c.criterion_id,
        VerificationMethod::StaticCheck,
        ValidationAttemptStatus::Passed,
    )];
    let report = assess_plan_validation(&[c], &attempts);
    assert_eq!(report.criteria[0].status, ValidationStatus::Blocked);
    assert_eq!(report.status, PlanValidationStatus::Blocked);
    assert!(!report.warnings.is_empty());
}

#[test]
fn empty_criteria_cannot_complete_a_plan() {
    let report = assess_plan_validation(&[], &[]);
    assert_eq!(report.status, PlanValidationStatus::Incomplete);
    assert!(!report.can_mark_complete);
}
