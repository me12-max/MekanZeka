// ============================================================
// src/ai/providers/openai.rs
//
// OpenAI: OpenAiCompatibleProvider üzerinde ince cephe.
// Mevcut `OpenAiProvider::from_key` / `with_model` / `new` API korunur.
// ============================================================

use crate::ai::errors::AiError;
use crate::ai::providers::openai_compatible::OpenAiCompatibleProvider;

pub type OpenAiProvider = OpenAiCompatibleProvider;

impl OpenAiCompatibleProvider {
    /// Geriye dönük: OPENAI_API_KEY env.
    pub fn new() -> Result<Self, AiError> {
        Self::openai_from_env()
    }

    /// Geriye dönük: kullanıcı key → OpenAI host.
    pub fn from_key(api_key: impl Into<String>) -> Self {
        Self::openai_from_key(api_key)
    }
}
