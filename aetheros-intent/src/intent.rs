//! Kullanıcı niyeti (UserIntent).

use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum IntentKind {
    Feature,
    Bugfix,
    Refactor,
    Docs,
    Research,
    Architecture,
    /// Tek dosya / küçük metin düzenlemesi.
    Chore,
    #[default]
    General,
}

// LLM çıktısındaki bilinmeyen ikincil intent türlerini güvenle atlar.
fn deserialize_intent_kinds<'de, D>(deserializer: D) -> Result<Vec<IntentKind>, D::Error>
where
    D: serde::Deserializer<'de>,
{
    let values = Vec::<serde_json::Value>::deserialize(deserializer)?;

    Ok(values
        .iter()
        .filter_map(serde_json::Value::as_str)
        .filter_map(|value| match value.trim().to_ascii_lowercase().as_str() {
            "feature" => Some(IntentKind::Feature),
            "bugfix" => Some(IntentKind::Bugfix),
            "refactor" => Some(IntentKind::Refactor),
            "docs" => Some(IntentKind::Docs),
            "research" => Some(IntentKind::Research),
            "architecture" => Some(IntentKind::Architecture),
            "chore" => Some(IntentKind::Chore),
            "general" => Some(IntentKind::General),
            _ => None,
        })
        .collect())
}

/// Çıkarılmış kullanıcı niyeti.
///
/// `confidence`, sınıflandırıcının (model veya heuristic) genel eminliğini
/// ifade eder; kanıt gücü (`analysis.evidence` + `EvidenceOrigin`) ayrı bir
/// kavramdır. Yüksek confidence, kanıtın kullanıcı tarafından doğrulandığı
/// anlamına gelmez. SentetikFallback origin'li kayıtlar gerçek kullanıcı
/// kanıtı gibi yorumlanmamalıdır.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct UserIntent {
    pub id: Uuid,
    pub raw_text: String,
    pub kind: IntentKind,
    /// 0.0–1.0 — sınıflandırıcı eminliği (kanıt gücünden bağımsız).
    pub confidence: f32,
    pub language: Option<String>,
    pub created_at: DateTime<Utc>,
    #[serde(default)]
    pub tags: Vec<String>,
    /// Yapılandırılmış, çok boyutlu niyet analizi (eski JSON'larla uyumlu).
    #[serde(default)]
    pub analysis: IntentAnalysis,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct IntentAnalysis {
    #[serde(default, deserialize_with = "deserialize_intent_kinds")]
    pub secondary: Vec<IntentKind>,
    #[serde(default)]
    pub goals: Vec<IntentGoal>,
    #[serde(default)]
    pub constraints: Vec<IntentConstraint>,
    #[serde(default)]
    pub expected_outcomes: Vec<String>,
    #[serde(default)]
    pub risk_level: RiskLevel,
    #[serde(default)]
    pub evidence: Vec<IntentEvidence>,
    #[serde(default)]
    pub unknowns: Vec<String>,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RiskLevel {
    #[default]
    Low,
    Medium,
    High,
    Critical,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct IntentGoal {
    pub description: String,
    #[serde(default)]
    pub priority: crate::requirement::Priority,
}

/// Typed constraint category. Phrase-level extraction maps into these kinds so
/// hosts and checkers can reason without string matching alone.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ConstraintKind {
    /// Do not change existing architecture / module boundaries.
    PreserveArchitecture,
    /// Do not change or break the public API surface.
    PreserveApi,
    /// Do not delete or remove existing tests.
    PreserveExistingTests,
    /// Do not touch the database / migrations / schema.
    NoDatabaseTouch,
    /// Prefer the smallest viable change.
    MinimalChange,
    /// No breaking changes / backward compatibility required.
    NoBreakingChange,
    /// Scope limited to a named file or module.
    ScopeLimited,
    /// Unclassified free-text constraint (legacy / model-only).
    #[default]
    Custom,
}

/// Executable-ish predicate attached to a constraint. Evaluators are optional;
/// when absent the constraint is advisory text only.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case", tag = "type")]
pub enum ConstraintPredicate {
    /// Proposed work must not mention or target these tokens (normalized).
    ForbidTokens { tokens: Vec<String> },
    /// Proposed work must stay within these scope tokens when present.
    RequireScopeTokens { tokens: Vec<String> },
    /// Soft signal: task text should not claim destructive actions on the target.
    ForbidDestructiveOn { target_tokens: Vec<String> },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct IntentConstraint {
    pub description: String,
    #[serde(default = "default_mandatory")]
    pub mandatory: bool,
    /// Structured kind for checkers and host policy. Defaults to Custom for
    /// older serialized payloads.
    #[serde(default)]
    pub kind: ConstraintKind,
    /// Optional machine-checkable predicate. `None` means description-only.
    #[serde(default)]
    pub predicate: Option<ConstraintPredicate>,
}
fn default_mandatory() -> bool {
    true
}

impl IntentConstraint {
    pub fn new(description: impl Into<String>, mandatory: bool) -> Self {
        Self {
            description: description.into(),
            mandatory,
            kind: ConstraintKind::Custom,
            predicate: None,
        }
    }

    pub fn with_kind(mut self, kind: ConstraintKind) -> Self {
        self.kind = kind;
        self
    }

    pub fn with_predicate(mut self, predicate: ConstraintPredicate) -> Self {
        self.predicate = Some(predicate);
        self
    }
}

/// Kanıtın kökeni — sentetik fallback ile kullanıcı/model kanıtını ayırt eder.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum EvidenceOrigin {
    /// Kullanıcının açıkça belirttiği ifade veya doğrudan alıntı.
    UserExplicit,
    /// Kullanıcı girdisinden kural/sezgi ile çıkarılan.
    HeuristicInferred,
    /// LLM tarafından yorumlanan veya tahmin edilen (ama uydurulmamış).
    ModelInferred,
    /// Proje bağlamından (dosya, kural, framework) elde edilen.
    ProjectContext,
    /// Model/heuristic boş döndüğünde üretilen yedek kayıt.
    #[default]
    SyntheticFallback,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct IntentEvidence {
    pub claim: String,
    /// Kaynak metin veya açıklama (mümkünse kullanıcı girdisinden exact phrase).
    pub source: String,
    /// Kanıtın nasıl üretildiği. Eski serileştirmelerde yoksa SyntheticFallback varsayılır.
    #[serde(default)]
    pub origin: EvidenceOrigin,
}

/// Locale-aware normalization for intent matching. Turkish dotted/dotless I is
/// handled explicitly; combining dot marks from decomposed input are discarded.
/// Safe punctuation and excess whitespace are collapsed so equivalent goals
/// ("API endpoint ekle." vs "api endpoint ekle") match without false merges
/// of distinct actions.
///
/// This function is **identity-preserving for action verbs**: it does not stem
/// or strip morphology. Use [`fold_term_for_matching`] only inside term-set
/// coverage helpers where light case/plural folding reduces false negatives
/// without collapsing distinct obligations.
pub fn normalize_for_matching(text: &str) -> String {
    let mut normalized = String::with_capacity(text.len());
    // Resolve I per token so English uppercase words in a Turkish sentence still
    // normalize correctly (e.g. "İŞLEM IMPLEMENT" -> "işlem implement").
    for segment in text.split_inclusive(char::is_whitespace) {
        let has_turkish_signal = segment.chars().any(|c| "çğıöşüÇĞÖŞÜİı".contains(c));
        for ch in segment.chars() {
            match ch {
                'I' if has_turkish_signal => normalized.push('ı'),
                'I' => normalized.push('i'),
                'İ' => normalized.push('i'),
                '\u{0307}' => {}
                // Güvenli noktalama: eşdeğerlik için yok say (eylem ayrımını bozmaz).
                '.' | ',' | ';' | ':' | '!' | '?' | '"' | '\'' | '“' | '”' | '‘' | '’' => {}
                _ => normalized.extend(ch.to_lowercase()),
            }
        }
    }
    // Çoklu boşlukları tek boşluğa indir.
    let collapsed: String = normalized.split_whitespace().collect::<Vec<_>>().join(" ");
    collapsed
}

/// Light, conservative morphology fold for **term-set matching only**.
///
/// Strips a single common Turkish case/plural suffix when the remaining stem is
/// still long enough (≥ 4 chars). Does **not** touch English words, short
/// tokens, or action-critical endings that would collapse distinct verbs
/// (e.g. "ekle" / "ekler" is left alone because the stem would be too short).
///
/// This is intentionally weaker than a real stemmer: false merges of distinct
/// user obligations are worse than a missed lexical match.
pub fn fold_term_for_matching(term: &str) -> String {
    let t = term.trim();
    if t.chars().count() < 5 {
        return t.to_owned();
    }

    // Longest-first; only one strip pass.
    // Compound plural/case forms so "testleri" → "test" (not "testler" via a
    // trailing single vowel). Single-vowel endings are intentionally omitted:
    // they would mangle base forms that already end in ı/i ("kullanıcı") and
    // English stems ("multi").
    const SUFFIXES: &[&str] = &[
        "lardan", "lerden", "ları", "leri", "larda", "lerde", "daki", "deki", "taki", "teki",
        "dan", "den", "tan", "ten", "nın", "nin", "nun", "nün", "nı", "ni", "nu", "nü", "lar",
        "ler", "ın", "in", "un", "ün", "ya", "ye", "na", "ne",
    ];

    for suffix in SUFFIXES {
        if let Some(stem) = t.strip_suffix(suffix) {
            if stem.chars().count() >= 4 {
                return stem.to_owned();
            }
        }
    }
    t.to_owned()
}

/// Geriye uyum takma adı.
pub type Intent = UserIntent;

impl UserIntent {
    pub fn new(raw_text: impl Into<String>, kind: IntentKind, confidence: f32) -> Self {
        Self {
            id: Uuid::new_v4(),
            raw_text: raw_text.into(),
            kind,
            confidence: confidence.clamp(0.0, 1.0),
            language: None,
            created_at: Utc::now(),
            tags: Vec::new(),
            analysis: IntentAnalysis::default(),
        }
    }
}

#[cfg(test)]
mod normalize_tests {
    use super::{fold_term_for_matching, normalize_for_matching};

    #[test]
    fn turkish_i_and_punctuation() {
        assert_eq!(normalize_for_matching("İŞLEM."), "işlem");
        assert_eq!(
            normalize_for_matching("API endpoint ekle!"),
            "api endpoint ekle"
        );
    }

    #[test]
    fn fold_does_not_break_short_action_verbs() {
        for verb in ["ekle", "sil", "düzelt", "koru", "yaz", "fix", "add", "keep"] {
            assert_eq!(fold_term_for_matching(verb), verb);
        }
    }

    #[test]
    fn fold_strips_common_turkish_plural_case() {
        assert_eq!(fold_term_for_matching("testleri"), "test");
        assert_eq!(fold_term_for_matching("kullanıcılar"), "kullanıcı");
        assert_eq!(fold_term_for_matching("dosyadan"), "dosya");
    }
}
