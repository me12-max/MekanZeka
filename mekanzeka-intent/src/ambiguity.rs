use crate::context::ProjectContextSnapshot;
use crate::intent::{normalize_for_matching, EvidenceOrigin, RiskLevel, UserIntent};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AmbiguityLevel {
    None,
    Low,
    Medium,
    High,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RecommendedAction {
    #[default]
    Proceed,
    GatherContext,
    AskClarifyingQuestion,
    RequireApproval,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AmbiguityReport {
    pub level: AmbiguityLevel,
    pub reasons: Vec<String>,
    pub clarifying_questions: Vec<String>,
    #[serde(default)]
    pub recommended_action: RecommendedAction,
    #[serde(default)]
    pub decision_risk: RiskLevel,
}

impl AmbiguityReport {
    /// Kullanıcı sorusu veya onay gerektiren durumlar engelleyicidir.
    /// GatherContext tek başına her zaman engellemez; pipeline bağlam yeterliliğine bakar.
    pub fn is_blocking(&self) -> bool {
        matches!(
            self.recommended_action,
            RecommendedAction::AskClarifyingQuestion | RecommendedAction::RequireApproval
        )
    }

    pub fn needs_approval(&self) -> bool {
        matches!(self.recommended_action, RecommendedAction::RequireApproval)
    }

    pub fn needs_context(&self) -> bool {
        matches!(self.recommended_action, RecommendedAction::GatherContext)
    }

    /// Yüksek riskli işlemde planlamaya devam etmek için yeterli proje bağlamı var mı?
    ///
    /// Geniş bir workspace listesi tek başına yeterli sayılmaz; etki alanını
    /// daraltan odak (açık dosya / tek hedef yol) veya açık kurallar gerekir.
    pub fn context_is_sufficient(&self, ctx: &ProjectContextSnapshot) -> bool {
        if !self.needs_context() {
            return true;
        }
        let focused_open = ctx.open_files.len() == 1;
        let focused_path = ctx.open_files.is_empty() && ctx.existing_paths.len() == 1;
        let has_guiding_rules = !ctx.rules.is_empty();
        // Birden fazla açık dosya da "kullanıcı odak sağlamış" kabul edilir (2–5).
        let small_focus_set = !ctx.open_files.is_empty() && ctx.open_files.len() <= 5;
        focused_open || focused_path || has_guiding_rules || small_focus_set
    }
}

fn contains_phrase(text: &str, phrase: &str) -> bool {
    let words: Vec<String> = text
        .split_whitespace()
        .map(|word| {
            word.trim_matches(|c: char| !c.is_alphanumeric())
                .to_string()
        })
        .collect();
    let phrase_words: Vec<String> = phrase.split_whitespace().map(str::to_string).collect();
    !phrase_words.is_empty()
        && words.windows(phrase_words.len()).any(|window| {
            window
                .iter()
                .map(String::as_str)
                .eq(phrase_words.iter().map(String::as_str))
        })
}

pub fn analyze(intent: &UserIntent) -> AmbiguityReport {
    analyze_with_context(intent, &ProjectContextSnapshot::default())
}

pub fn analyze_with_context(intent: &UserIntent, ctx: &ProjectContextSnapshot) -> AmbiguityReport {
    let text = intent.raw_text.trim();
    let lower = normalize_for_matching(text);
    let mut reasons = Vec::new();
    let mut questions = Vec::new();
    let vague_only = [
        "bir",
        "şey",
        "stuff",
        "something",
        "yap",
        "do",
        "it",
        "bunu",
        "şunu",
        "düzelt",
    ];

    // Catch a small set of high-confidence, same-subject contradictions. Keep this
    // deliberately explicit rather than guessing that every negation is a conflict.
    let conflict_pairs: &[(&str, &str, &str)] = &[
        (
            "mimariyi değiştirmeden",
            "mimariyi değiştir",
            "Mimariyi hem koruma hem değiştirme talebi çelişiyor.",
        ),
        (
            "mevcut mimariyi değiştirmeden",
            "mevcut mimariyi değiştir",
            "Mevcut mimariyi koruma ve değiştirme talepleri çelişiyor.",
        ),
        (
            "verileri silme",
            "verileri sil",
            "Verileri silme ve silme talimatları çelişiyor.",
        ),
        (
            "do not delete data",
            "delete data",
            "Data deletion instructions conflict.",
        ),
        (
            "without changing the architecture",
            "change the architecture",
            "Architecture preservation and change instructions conflict.",
        ),
    ];
    let conflict = conflict_pairs.iter().find(|(negative, positive, _)| {
        contains_phrase(&lower, negative) && contains_phrase(&lower, positive)
    });
    if let Some((_, _, explanation)) = conflict {
        reasons.push(format!("conflicting instructions: {explanation}"));
        questions.push(format!("{explanation} Hangisini uygulamalıyım?"));
    }
    let tokens: Vec<&str> = lower.split_whitespace().collect();
    // A large workspace is not automatically useful context for a vague request.
    // Treat context as resolving a short reference only when there is a focused target.
    let has_single_focus =
        ctx.open_files.len() == 1 || (ctx.open_files.is_empty() && ctx.existing_paths.len() == 1);
    let context_resolves_short =
        has_single_focus && (lower.contains("bunu") || lower.contains("şunu") || tokens.len() < 3);

    if tokens.is_empty() {
        reasons.push("target or desired outcome is underspecified".into());
        questions.push("Hangi davranışı veya dosyayı değiştirmemi istiyorsunuz?".into());
    } else if tokens.iter().all(|t| vague_only.contains(t)) {
        reasons.push("vague wording".into());
        if !context_resolves_short {
            questions.push("Hangi davranışı veya dosyayı değiştirmemi istiyorsunuz?".into());
        }
    } else if tokens.len() <= 2 && !context_resolves_short && intent.confidence < 0.35 {
        reasons.push("target or desired outcome is underspecified".into());
        questions.push("Hangi davranışı veya dosyayı değiştirmemi istiyorsunuz?".into());
    }
    if intent.confidence < 0.35 {
        reasons.push(format!(
            "low extraction confidence ({:.2})",
            intent.confidence
        ));
    }
    if !intent.analysis.unknowns.is_empty() {
        reasons.push(format!(
            "{} unresolved intent unknown(s)",
            intent.analysis.unknowns.len()
        ));
    }

    // Kanıt güvenilirliği: yalnızca sentetik fallback kanıt varsa ve gerçek
    // (user/heuristic/model/context) kanıt yoksa, risk sinyalini zayıflatmadan
    // belirsizlik nedenine ekle. Güvenlik gate'lerini gevşetmez.
    let has_real_evidence = intent
        .analysis
        .evidence
        .iter()
        .any(|e| !matches!(e.origin, EvidenceOrigin::SyntheticFallback));
    let only_synthetic_evidence = !intent.analysis.evidence.is_empty() && !has_real_evidence;
    if only_synthetic_evidence {
        reasons.push(
            "evidence is synthetic fallback only; claims are not grounded in user input or context"
                .into(),
        );
    }

    let risk = intent.analysis.risk_level;
    if matches!(risk, RiskLevel::High | RiskLevel::Critical) {
        reasons.push("high-impact or difficult-to-reverse decision indicated".into());
        questions.push(
            "Kritik değişikliklerden önce etki alanı ve geri alma yaklaşımı doğrulansın mı?".into(),
        );
        // Yüksek risk + yalnızca sentetik kanıt → ek netleştirme iste (onay/ risk
        // seviyesini düşürmeden).
        if only_synthetic_evidence {
            questions.push(
                "Risk değerlendirmesi yedek kanıta dayanıyor; etkilenen dosya veya işlem kapsamını doğrulayın."
                    .into(),
            );
        }
    }

    let level = if reasons.is_empty() {
        AmbiguityLevel::None
    } else if conflict.is_some()
        || matches!(risk, RiskLevel::Critical)
        || (!questions.is_empty() && !context_resolves_short)
    {
        AmbiguityLevel::High
    } else if reasons.len() > 1 {
        AmbiguityLevel::Medium
    } else {
        AmbiguityLevel::Low
    };
    let recommended_action = if matches!(risk, RiskLevel::Critical) {
        RecommendedAction::RequireApproval
    } else if conflict.is_some() {
        RecommendedAction::AskClarifyingQuestion
    } else if matches!(risk, RiskLevel::High) {
        RecommendedAction::GatherContext
    } else if matches!(level, AmbiguityLevel::High) {
        RecommendedAction::AskClarifyingQuestion
    } else {
        RecommendedAction::Proceed
    };
    AmbiguityReport {
        level,
        reasons,
        clarifying_questions: questions,
        recommended_action,
        decision_risk: risk,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::intent::{IntentKind, UserIntent};

    #[test]
    fn clear_short_request_does_not_force_clarification() {
        let intent = UserIntent::new("README düzelt", IntentKind::Docs, 0.9);
        let report = analyze(&intent);
        assert!(!report.is_blocking());
        assert_eq!(report.recommended_action, RecommendedAction::Proceed);
    }

    #[test]
    fn vague_request_needs_clarification_without_focused_context() {
        let intent = UserIntent::new("bunu yap", IntentKind::General, 0.4);
        let report = analyze(&intent);
        assert_eq!(
            report.recommended_action,
            RecommendedAction::AskClarifyingQuestion
        );
    }

    #[test]
    fn one_open_file_can_resolve_a_short_reference() {
        let intent = UserIntent::new("bunu düzelt", IntentKind::Bugfix, 0.8);
        let mut ctx = ProjectContextSnapshot::default();
        ctx.open_files.push("src/main.rs".into());
        let report = analyze_with_context(&intent, &ctx);
        assert_eq!(report.recommended_action, RecommendedAction::Proceed);
    }

    #[test]
    fn contradictory_architecture_instructions_require_clarification() {
        let intent = UserIntent::new(
            "Mevcut mimariyi değiştirmeden mevcut mimariyi değiştir",
            IntentKind::Architecture,
            0.95,
        );
        let report = analyze(&intent);
        assert_eq!(report.level, AmbiguityLevel::High);
        assert_eq!(
            report.recommended_action,
            RecommendedAction::AskClarifyingQuestion
        );
        assert!(report.is_blocking());
        assert!(report
            .reasons
            .iter()
            .any(|r| r.contains("conflicting instructions")));
    }

    #[test]
    fn preserving_architecture_without_a_conflicting_instruction_can_proceed() {
        let intent = UserIntent::new(
            "Mevcut mimariyi değiştirmeden README dosyasını düzelt",
            IntentKind::Docs,
            0.9,
        );
        let report = analyze(&intent);
        assert!(!report
            .reasons
            .iter()
            .any(|r| r.contains("conflicting instructions")));
        assert_eq!(report.recommended_action, RecommendedAction::Proceed);
    }

    #[test]
    fn turkish_vague_request_asks_for_target_without_context() {
        let intent = UserIntent::new("Bunu yap", IntentKind::General, 0.4);
        let report = analyze(&intent);
        assert_eq!(
            report.recommended_action,
            RecommendedAction::AskClarifyingQuestion
        );
        assert!(!report.clarifying_questions.is_empty());
    }

    #[test]
    fn critical_destructive_intent_requires_approval() {
        let mut intent = UserIntent::new("tüm verileri sil", IntentKind::Bugfix, 0.8);
        intent.analysis.risk_level = RiskLevel::Critical;
        let report = analyze(&intent);
        assert_eq!(
            report.recommended_action,
            RecommendedAction::RequireApproval
        );
        assert!(report.is_blocking());
        assert!(report.needs_approval());
    }

    #[test]
    fn high_risk_gather_context_is_not_always_blocking() {
        let mut intent = UserIntent::new(
            "production auth akışını güvenli hale getir",
            IntentKind::Bugfix,
            0.85,
        );
        intent.analysis.risk_level = RiskLevel::High;
        let report = analyze(&intent);
        assert_eq!(report.recommended_action, RecommendedAction::GatherContext);
        assert!(!report.is_blocking());
        assert!(report.needs_context());
        assert!(!report.context_is_sufficient(&ProjectContextSnapshot::default()));

        // Geniş path listesi tek başına yeterli değil
        let noisy = ProjectContextSnapshot {
            existing_paths: (0..20).map(|i| format!("src/mod_{i}.rs")).collect(),
            ..Default::default()
        };
        assert!(
            !report.context_is_sufficient(&noisy),
            "unfocused path dump must not satisfy high-risk context"
        );

        // Tek odaklı açık dosya yeterli
        let ctx = ProjectContextSnapshot {
            open_files: vec!["src/auth.rs".into()],
            ..Default::default()
        };
        assert!(report.context_is_sufficient(&ctx));

        // Açık kurallar da yeterli
        let rules_ctx = ProjectContextSnapshot {
            rules: vec!["security review required".into()],
            ..Default::default()
        };
        assert!(report.context_is_sufficient(&rules_ctx));
    }
}
