//! Gerçek doğrulama denemelerini ve planın doğrulama durumunu izler.
//!
//! Bu modül komut çalıştırmaz. Çalıştırıcı/ajan, deneme sonucunu açıkça kaydeder.
use crate::pipeline::{AcceptanceCriterionTraceability, AcceptanceTraceabilityStatus};
use crate::requirement::VerificationMethod;
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ValidationAttemptStatus {
    Passed,
    Failed,
    Blocked,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ValidationStatus {
    /// Bu kriter için doğrulama denemesi kaydedilmedi.
    NotRun,
    Passed,
    Failed,
    Blocked,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ValidationAttempt {
    pub id: Uuid,
    pub criterion_id: Uuid,
    pub method: VerificationMethod,
    pub status: ValidationAttemptStatus,
    /// Çalıştırılan komut veya kullanılan doğrulama prosedürü; otomatik çalıştırılmaz.
    #[serde(default)]
    pub command: Option<String>,
    #[serde(default)]
    pub exit_code: Option<i32>,
    /// Hassas veri içermeyen, sınırlandırılmış çıktı özeti.
    #[serde(default)]
    pub output_excerpt: Option<String>,
    /// İsteğe bağlı rapor/artifact bağlantısı veya kanıt referansı.
    #[serde(default)]
    pub evidence_uri: Option<String>,
    pub started_at: DateTime<Utc>,
    #[serde(default)]
    pub finished_at: Option<DateTime<Utc>>,
    #[serde(default)]
    pub notes: Option<String>,
}

impl ValidationAttempt {
    pub fn new(
        criterion_id: Uuid,
        method: VerificationMethod,
        status: ValidationAttemptStatus,
    ) -> Self {
        Self {
            id: Uuid::new_v4(),
            criterion_id,
            method,
            status,
            command: None,
            exit_code: None,
            output_excerpt: None,
            evidence_uri: None,
            started_at: Utc::now(),
            finished_at: Some(Utc::now()),
            notes: None,
        }
    }
}

#[derive(Debug, Clone)]
pub struct CriterionValidationSummary {
    pub criterion_id: Uuid,
    pub criterion: String,
    pub status: ValidationStatus,
    pub latest_attempt_id: Option<Uuid>,
    pub declared_method: Option<VerificationMethod>,
    pub task_ids: Vec<Uuid>,
    pub reason: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum PlanValidationStatus {
    Complete,
    Incomplete,
    Failed,
    Blocked,
}

#[derive(Debug, Clone)]
pub struct PlanValidationReport {
    pub status: PlanValidationStatus,
    /// True only when there is at least one criterion and every criterion is linked,
    /// has a declared method, and its latest matching attempt passed.
    pub can_mark_complete: bool,
    pub criteria: Vec<CriterionValidationSummary>,
    pub warnings: Vec<String>,
}

/// İzlenebilir kabul kriterlerini kaydedilmiş denemelerle birleştirir.
/// En yeni deneme esas alınır; eski bir başarılı deneme, daha yeni başarısızlığı gizleyemez.
pub fn assess_plan_validation(
    criteria: &[AcceptanceCriterionTraceability],
    attempts: &[ValidationAttempt],
) -> PlanValidationReport {
    let mut warnings = Vec::new();
    let mut summaries = Vec::with_capacity(criteria.len());

    for criterion in criteria {
        let latest = attempts
            .iter()
            .filter(|attempt| attempt.criterion_id == criterion.criterion_id)
            .max_by(|left, right| {
                left.started_at
                    .cmp(&right.started_at)
                    .then_with(|| left.id.cmp(&right.id))
            });

        let mut reason = None;
        let status = if criterion.status == AcceptanceTraceabilityStatus::Unlinked {
            reason = Some("acceptance criterion is not linked to a task".to_string());
            ValidationStatus::NotRun
        } else if criterion.verification_method.is_none() {
            reason = Some("acceptance criterion has no declared verification method".to_string());
            ValidationStatus::NotRun
        } else if let Some(attempt) = latest {
            if Some(attempt.method) != criterion.verification_method {
                reason = Some(
                    "latest validation attempt method does not match the declared method"
                        .to_string(),
                );
                warnings.push(format!(
                    "validation method mismatch for acceptance criterion '{}': declared {:?}, attempted {:?}",
                    criterion.criterion, criterion.verification_method, attempt.method
                ));
                ValidationStatus::Blocked
            } else {
                match attempt.status {
                    ValidationAttemptStatus::Passed => ValidationStatus::Passed,
                    ValidationAttemptStatus::Failed => ValidationStatus::Failed,
                    ValidationAttemptStatus::Blocked => ValidationStatus::Blocked,
                }
            }
        } else {
            reason = Some("validation has not been run".to_string());
            ValidationStatus::NotRun
        };

        if let Some(ref why) = reason {
            warnings.push(format!("{}: {}", criterion.criterion, why));
        }
        summaries.push(CriterionValidationSummary {
            criterion_id: criterion.criterion_id,
            criterion: criterion.criterion.clone(),
            status,
            latest_attempt_id: latest.map(|attempt| attempt.id),
            declared_method: criterion.verification_method,
            task_ids: criterion.task_ids.clone(),
            reason,
        });
    }

    for attempt in attempts {
        if !criteria
            .iter()
            .any(|criterion| criterion.criterion_id == attempt.criterion_id)
        {
            warnings.push(format!(
                "validation attempt {} references an unknown acceptance criterion",
                attempt.id
            ));
        }
    }

    let status = if criteria.is_empty() {
        PlanValidationStatus::Incomplete
    } else if summaries
        .iter()
        .any(|item| item.status == ValidationStatus::Failed)
    {
        PlanValidationStatus::Failed
    } else if summaries
        .iter()
        .any(|item| item.status == ValidationStatus::Blocked)
    {
        PlanValidationStatus::Blocked
    } else if summaries
        .iter()
        .all(|item| item.status == ValidationStatus::Passed)
    {
        PlanValidationStatus::Complete
    } else {
        PlanValidationStatus::Incomplete
    };
    let can_mark_complete = status == PlanValidationStatus::Complete;

    PlanValidationReport {
        status,
        can_mark_complete,
        criteria: summaries,
        warnings,
    }
}
