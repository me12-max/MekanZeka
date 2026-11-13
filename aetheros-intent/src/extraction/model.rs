use crate::context::ProjectContextSnapshot;
use crate::errors::Result;
use crate::intent::{
    EvidenceOrigin, IntentAnalysis, IntentEvidence, IntentGoal, IntentKind, RiskLevel, UserIntent,
};
use crate::provider::{parse_json, StructuredLlm, StructuredRequest};
use serde::Deserialize;
use std::sync::Arc;

pub trait IntentExtractor: Send + Sync {
    fn extract(&self, input: &str) -> Result<UserIntent>;

    fn extract_with_context(
        &self,
        input: &str,
        _ctx: &ProjectContextSnapshot,
    ) -> Result<UserIntent> {
        self.extract(input)
    }
}

#[derive(Debug, Deserialize)]
struct IntentJson {
    kind: String,
    confidence: f32,
    #[serde(default)]
    tags: Vec<String>,
    #[serde(default)]
    language: Option<String>,
    #[serde(default)]
    analysis: Option<IntentAnalysis>,
}

fn parse_kind(s: &str) -> Option<IntentKind> {
    match s.trim().to_ascii_lowercase().as_str() {
        "feature" => Some(IntentKind::Feature),
        "bugfix" | "bug" | "fix" => Some(IntentKind::Bugfix),
        "refactor" => Some(IntentKind::Refactor),
        "docs" | "doc" => Some(IntentKind::Docs),
        "research" => Some(IntentKind::Research),
        "architecture" => Some(IntentKind::Architecture),
        "chore" => Some(IntentKind::Chore),
        "general" => Some(IntentKind::General),
        _ => None,
    }
}

fn source_is_grounded(source: &str, input: &str, ctx: &ProjectContextSnapshot) -> bool {
    let candidate = crate::intent::normalize_for_matching(source);
    if candidate.is_empty() {
        return false;
    }
    let mut allowed_sources: Vec<&str> = vec![input];
    allowed_sources.extend(ctx.project_language.iter().map(String::as_str));
    allowed_sources.extend(ctx.framework_hints.iter().map(String::as_str));
    allowed_sources.extend(ctx.existing_paths.iter().map(String::as_str));
    allowed_sources.extend(ctx.rules.iter().map(String::as_str));
    allowed_sources.extend(ctx.git_head.iter().map(String::as_str));
    allowed_sources.extend(ctx.open_files.iter().map(String::as_str));
    allowed_sources.into_iter().any(|allowed| {
        let normalized = crate::intent::normalize_for_matching(allowed);
        !normalized.is_empty() && normalized.contains(&candidate)
    })
}

/// LLM tabanlı intent çıkarıcı — host `StructuredLlm` bağlar.
pub struct ModelIntentExtractor {
    llm: Arc<dyn StructuredLlm>,
}

impl ModelIntentExtractor {
    pub fn new(llm: Arc<dyn StructuredLlm>) -> Self {
        Self { llm }
    }
}

impl IntentExtractor for ModelIntentExtractor {
    fn extract(&self, input: &str) -> Result<UserIntent> {
        self.extract_with_context(input, &ProjectContextSnapshot::default())
    }

    fn extract_with_context(
        &self,
        input: &str,
        ctx: &ProjectContextSnapshot,
    ) -> Result<UserIntent> {
        let system = r#"You classify software engineering intents.
        
        Respond with ONLY one valid JSON object matching this structure:
        {
          "kind": "feature|bugfix|refactor|docs|research|architecture|chore|general",
          "confidence": 0.0,
          "tags": [],
          "language": "en|tr",
          "analysis": {
            "secondary": [],
            "goals": [
              {"description": "...", "priority": "low|medium|high|critical"}
            ],
            "constraints": [
              {"description": "...", "mandatory": true}
            ],
            "expected_outcomes": [],
            "risk_level": "low|medium|high|critical",
            "evidence": [
              {"claim": "...", "source": "exact user phrase"}
            ],
            "unknowns": []
          }
        }
        
        Rules:
        - "kind" must be exactly one of the listed values.
        - "confidence" must be a number between 0.0 and 1.0.
        - "analysis.secondary" may contain only these values:
          feature, bugfix, refactor, docs, research, architecture, chore, general.
        - Never put labels such as testing, security, performance, or deployment
          in "analysis.secondary". Put relevant labels in "tags" instead.
        - Each goal priority must be exactly low, medium, high, or critical.
        - "risk_level" must be exactly low, medium, high, or critical.
        - "language" must be "tr" or "en".
        - "tags", "secondary", "expected_outcomes", and "unknowns" must be arrays.
        - Do not invent evidence. Every evidence source must be an exact phrase
          from the user's input or explicitly provided context.
        - Include only claims supported by the input/context.
        - Use empty arrays when information is absent.
        - Do not include Markdown fences or explanatory text outside the JSON."#
            .to_string();
        let user = format!(
            "Input: {input}\nContext language: {:?}\nFrameworks: {:?}\nExisting paths: {:?}\nOpen files: {:?}\nGit head: {:?}\nRules: {:?}",
            ctx.project_language, ctx.framework_hints, ctx.existing_paths,
            ctx.open_files, ctx.git_head, ctx.rules
        );
        let resp = self.llm.complete_structured(&StructuredRequest {
            system,
            user,
            schema_name: Some("user_intent".into()),
            temperature: Some(0.1),
        })?;
        let parsed: IntentJson = parse_json(&resp.content)?;
        let kind = parse_kind(&parsed.kind).ok_or_else(|| {
            crate::errors::IntentError::Extraction(format!(
                "model returned unsupported intent kind: {}",
                parsed.kind
            ))
        })?;
        if !parsed.confidence.is_finite() || !(0.0..=1.0).contains(&parsed.confidence) {
            return Err(crate::errors::IntentError::Extraction(
                "model confidence must be a finite number between 0 and 1".into(),
            ));
        }
        let mut intent = UserIntent::new(input, kind, parsed.confidence);
        intent.tags = parsed
            .tags
            .into_iter()
            .filter(|tag| !tag.trim().is_empty())
            .map(|tag| tag.trim().to_string())
            .collect();
        intent.language = parsed
            .language
            .filter(|lang| matches!(lang.as_str(), "tr" | "en"));
        intent.analysis = parsed.analysis.unwrap_or_default();

        // A model cannot turn an invented quote into user evidence. Retain evidence
        // only when its source is grounded in the input or the supplied context.
        intent
            .analysis
            .evidence
            .retain(|evidence| source_is_grounded(&evidence.source, input, ctx));
        if intent.analysis.goals.is_empty()
            && !super::heuristic::is_negative_or_prohibitory(input.trim())
        {
            // Preserve the legacy fallback for ordinary requests, but never turn
            // a pure prohibition into an actionable goal just to fill the list.
            intent.analysis.goals.push(IntentGoal {
                description: input.trim().to_string(),
                priority: if matches!(intent.kind, IntentKind::Bugfix | IntentKind::Architecture) {
                    crate::requirement::Priority::High
                } else {
                    crate::requirement::Priority::Medium
                },
            });
        }
        if intent.analysis.evidence.is_empty() {
            intent.analysis.evidence.push(IntentEvidence {
                claim: format!("intent kind inferred as {:?}", intent.kind),
                source: input.to_string(),
                origin: EvidenceOrigin::SyntheticFallback,
            });
        } else {
            // Provenance is assigned by the trusted extractor, never by model JSON.
            // Even a model-supplied "user_explicit" origin remains model-inferred.
            for ev in &mut intent.analysis.evidence {
                ev.origin = EvidenceOrigin::ModelInferred;
            }
        }
        // Be conservative when a model omits explicit risk information.
        if matches!(intent.kind, IntentKind::Architecture)
            && matches!(intent.analysis.risk_level, RiskLevel::Low)
            && [
                "production",
                "üretim",
                "security",
                "güvenlik",
                "migration",
                "veri kaybı",
            ]
            .iter()
            .any(|marker| crate::intent::normalize_for_matching(input).contains(marker))
        {
            intent.analysis.risk_level = RiskLevel::High;
        }
        Ok(intent)
    }
}

#[cfg(test)]
mod stage7_tests {
    use super::*;
    use crate::provider::StaticJsonLlm;

    fn extractor(json: &str) -> ModelIntentExtractor {
        ModelIntentExtractor::new(Arc::new(StaticJsonLlm {
            content: json.into(),
        }))
    }

    #[test]
    fn rejects_out_of_range_or_non_finite_confidence() {
        for confidence in ["1.1", "-0.1", "NaN"] {
            let json = format!(r#"{{"kind":"feature","confidence":{confidence}}}"#);
            assert!(
                extractor(&json).extract("yeni özellik ekle").is_err(),
                "{confidence}"
            );
        }
    }

    #[test]
    fn rejects_unknown_intent_kind_instead_of_silently_generalizing() {
        let model = extractor(r#"{"kind":"deploy_everything","confidence":0.9}"#);
        assert!(model.extract("yeni özellik ekle").is_err());
    }

    #[test]
    fn drops_model_evidence_not_grounded_in_input_or_context() {
        let model = extractor(
            r#"{
            "kind":"bugfix","confidence":0.9,
            "analysis":{"evidence":[
                {"claim":"user asked to fix login","source":"Login hatasını düzelt","origin":"user_explicit"},
                {"claim":"user approved deleting production data","source":"production verilerini silmeyi onayladı"}
            ]}
        }"#,
        );
        let intent = model.extract("Login hatasını düzelt").unwrap();
        assert_eq!(intent.analysis.evidence.len(), 1);
        assert_eq!(intent.analysis.evidence[0].source, "Login hatasını düzelt");
        assert_eq!(
            intent.analysis.evidence[0].origin,
            EvidenceOrigin::ModelInferred
        );
    }

    #[test]
    fn accepts_evidence_grounded_in_explicit_project_context() {
        let model = extractor(
            r#"{
            "kind":"refactor","confidence":0.9,
            "analysis":{"evidence":[
                {"claim":"focused file is relevant","source":"src/auth/login.rs"}
            ]}
        }"#,
        );
        let mut ctx = ProjectContextSnapshot::default();
        ctx.open_files.push("src/auth/login.rs".into());
        let intent = model.extract_with_context("bunu düzenle", &ctx).unwrap();
        assert_eq!(intent.analysis.evidence.len(), 1);
    }
}
