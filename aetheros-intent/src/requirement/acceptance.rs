use serde::{Deserialize, Serialize};
use uuid::Uuid;

/// Kabul kriterinin nasıl doğrulanacağı.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum VerificationMethod {
    /// Otomatik test (unit / integration / e2e).
    Test,
    /// Statik analiz, lint, tip kontrolü.
    StaticCheck,
    /// Ölçülebilir metrik (performans, boyut, süre…).
    Measurement,
    /// İnsan incelemesi / manuel kontrol.
    HumanReview,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AcceptanceCriterion {
    pub id: Uuid,
    pub text: String,
    /// Kritik riskte bu alan zorunlu kabul edilir.
    #[serde(default)]
    pub verification: Option<VerificationMethod>,
}

impl AcceptanceCriterion {
    pub fn new(text: impl Into<String>) -> Self {
        Self {
            id: Uuid::new_v4(),
            text: text.into(),
            verification: None,
        }
    }

    pub fn with_verification(mut self, method: VerificationMethod) -> Self {
        self.verification = Some(method);
        self
    }
}
