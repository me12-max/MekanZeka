// ============================================================
// src/ai/providers/openai_compatible.rs
//
// OpenAI Chat Completions wire format — paylaşılan transport.
//
//   openai → https://api.openai.com/v1
//   xai    → https://api.x.ai/v1
//
// Streaming kapalı. max_completion_tokens kullanılır.
// ============================================================

use async_trait::async_trait;
use serde::{Deserialize, Serialize};
use tracing::{debug, warn};

use crate::ai::errors::AiError;
use crate::ai::inference::request::InferenceRequest;
use crate::ai::inference::response::InferenceResponse;
use crate::ai::providers::provider::ModelProvider;

const DEFAULT_OPENAI_BASE: &str = "https://api.openai.com/v1";
const DEFAULT_XAI_BASE: &str = "https://api.x.ai/v1";
const DEFAULT_OPENAI_MODEL: &str = "gpt-5.5";
const DEFAULT_XAI_MODEL: &str = "grok-4.7";

#[derive(Debug, Serialize)]
struct ChatRequest {
    model: String,
    messages: Vec<ChatMessage>,
    max_completion_tokens: usize,
    temperature: f64,
}

#[derive(Debug, Serialize)]
struct ChatMessage {
    role: String,
    content: String,
}

#[derive(Debug, Deserialize)]
struct ChatResponse {
    choices: Vec<ChatChoice>,
    #[serde(default)]
    usage: Option<ChatUsage>,
}

#[derive(Debug, Deserialize)]
struct ChatChoice {
    message: ChatResponseMessage,
}

#[derive(Debug, Deserialize)]
struct ChatResponseMessage {
    content: Option<String>,
}

#[derive(Debug, Deserialize)]
struct ChatUsage {
    #[serde(default)]
    prompt_tokens: usize,
    #[serde(default)]
    completion_tokens: usize,
}

pub struct OpenAiCompatibleProvider {
    id: &'static str,
    api_key: String,
    model: String,
    base_url: String,
    client: reqwest::Client,
}

impl OpenAiCompatibleProvider {
    pub fn openai_from_key(api_key: impl Into<String>) -> Self {
        Self {
            id: "openai",
            api_key: api_key.into(),
            model: DEFAULT_OPENAI_MODEL.to_string(),
            base_url: DEFAULT_OPENAI_BASE.to_string(),
            client: super::net::build_client(),
        }
    }

    pub fn xai_from_key(api_key: impl Into<String>) -> Self {
        Self {
            id: "xai",
            api_key: api_key.into(),
            model: DEFAULT_XAI_MODEL.to_string(),
            base_url: DEFAULT_XAI_BASE.to_string(),
            client: super::net::build_client(),
        }
    }

    pub fn openai_from_env() -> Result<Self, AiError> {
        let api_key = std::env::var("OPENAI_API_KEY").map_err(|_| {
            warn!("OPENAI_API_KEY not set");
            AiError::ProviderUnavailable
        })?;
        Ok(Self::openai_from_key(api_key))
    }

    pub fn xai_from_env() -> Result<Self, AiError> {
        let api_key = std::env::var("XAI_API_KEY").map_err(|_| {
            warn!("XAI_API_KEY not set");
            AiError::ProviderUnavailable
        })?;
        Ok(Self::xai_from_key(api_key))
    }

    pub fn with_model(mut self, model: impl Into<String>) -> Self {
        self.model = model.into();
        self
    }

    pub fn with_base_url(mut self, base_url: impl Into<String>) -> Self {
        let mut base = base_url.into();
        while base.ends_with('/') {
            base.pop();
        }
        if !base.is_empty() {
            self.base_url = base;
        }
        self
    }
}

#[async_trait]
impl ModelProvider for OpenAiCompatibleProvider {
    fn provider_id(&self) -> &'static str {
        self.id
    }

    fn supports_streaming(&self) -> bool {
        false
    }

    async fn infer(&self, request: InferenceRequest) -> Result<InferenceResponse, AiError> {
        debug!(
            provider = self.id,
            model = %self.model,
            base = %self.base_url,
            max_tokens = request.max_tokens,
            "OpenAI-compatible inference"
        );

        let mut messages = Vec::with_capacity(2);
        if let Some(system) = request.system_prompt.clone() {
            messages.push(ChatMessage {
                role: "system".to_string(),
                content: system,
            });
        }
        messages.push(ChatMessage {
            role: "user".to_string(),
            content: request.prompt.clone(),
        });

        let body = ChatRequest {
            model: self.model.clone(),
            messages,
            max_completion_tokens: request.max_tokens,
            temperature: request.temperature as f64,
        };

        let url = format!("{}/chat/completions", self.base_url);
        let builder = self
            .client
            .post(&url)
            .header("Authorization", format!("Bearer {}", self.api_key))
            .header("content-type", "application/json")
            .json(&body);

        let response = super::net::send_with_retry(builder, self.id).await?;
        let status = response.status();

        if status == reqwest::StatusCode::TOO_MANY_REQUESTS {
            warn!(provider = self.id, "rate limit");
            return Err(AiError::RateLimited);
        }

        if status.is_server_error() {
            return Err(AiError::ProviderFailure {
                message: format!("{} server error: {}", self.id, status),
            });
        }

        if !status.is_success() {
            let body = response.text().await.unwrap_or_default();
            return Err(AiError::ProviderFailure {
                message: format!("{} error {}: {}", self.id, status, body),
            });
        }

        let parsed: ChatResponse = response
            .json()
            .await
            .map_err(|e| AiError::ProviderFailure {
                message: e.to_string(),
            })?;

        let output = parsed
            .choices
            .first()
            .and_then(|c| c.message.content.clone())
            .unwrap_or_default();

        let tokens_used = parsed
            .usage
            .map(|u| u.prompt_tokens + u.completion_tokens)
            .unwrap_or(0);

        debug!(provider = self.id, tokens_used, "inference complete");

        Ok(InferenceResponse {
            output,
            tokens_used,
        })
    }
}
