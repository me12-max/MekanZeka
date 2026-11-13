//! Sezgisel (heuristic) intent çıkarıcı.
//!
//! Model yokken veya model düşük güven verdiğinde kullanılan, kural + sinyal tabanlı
//! sınıflandırıcı. Yapılandırılmış `IntentAnalysis` alanlarını (goals, constraints,
//! risk, secondary, outcomes, evidence, unknowns) mümkün olduğunca doldurur.

use crate::context::ProjectContextSnapshot;
use crate::errors::{IntentError, Result};
use crate::extraction::model::IntentExtractor;
use crate::intent::{
    normalize_for_matching, EvidenceOrigin, IntentConstraint, IntentEvidence, IntentGoal,
    IntentKind, RiskLevel, UserIntent,
};
use crate::requirement::Priority;

#[derive(Debug, Default, Clone)]
pub struct HeuristicExtractor;

impl IntentExtractor for HeuristicExtractor {
    fn extract(&self, input: &str) -> Result<UserIntent> {
        self.extract_with_context(input, &ProjectContextSnapshot::default())
    }

    fn extract_with_context(
        &self,
        input: &str,
        ctx: &ProjectContextSnapshot,
    ) -> Result<UserIntent> {
        let trimmed = input.trim();
        if trimmed.is_empty() {
            return Err(IntentError::EmptyInput);
        }

        let lower = normalize_text(trimmed);
        let (kind, confidence, mut tags) = classify(&lower);
        let mut intent = UserIntent::new(trimmed, kind, confidence);
        intent.language = detect_lang(trimmed).or_else(|| {
            // Bağlamda açık dil varsa ve girdi belirsizse kullan; uydurma yok.
            ctx.project_language
                .as_ref()
                .map(|lang| lang.trim().to_ascii_lowercase())
                .filter(|lang| lang == "tr" || lang == "en")
        });

        // Domain / konu etiketleri
        tags.extend(extract_domain_tags(&lower));
        // Framework ipuçları yalnızca kullanıcı metninde veya etiketlerde
        // zaten geçen alanlarla kesiştiğinde eklenir (uydurma yok).
        for hint in &ctx.framework_hints {
            let h = normalize_for_matching(hint);
            if !h.is_empty()
                && (lower.contains(&h) || tags.iter().any(|t| normalize_for_matching(t) == h))
                && !contains_tag(&tags, hint)
            {
                tags.push(hint.clone());
            }
        }
        tags.sort();
        tags.dedup();
        intent.tags = tags;

        // Kanıt: birincil sınıflandırma (sezgisel çıkarım; sentetik fallback değil)
        intent.analysis.evidence.push(IntentEvidence {
            claim: format!("primary kind={kind:?} confidence={confidence:.2}"),
            source: trimmed.to_string(),
            origin: EvidenceOrigin::HeuristicInferred,
        });

        // Kısa referans ("bunu", "şunu") + tek odaklı açık dosya → bağlam kanıtı
        // ekle; dosya yolu uydurulmaz, yalnızca ctx.open_files'tan alınır.
        apply_focused_file_context(&mut intent, &lower, ctx);

        // Hedefler (ham metni olduğu gibi koymak yerine daha temiz özet)
        intent.analysis.goals = extract_goals(trimmed, kind);

        // İkincil niyetler
        intent.analysis.secondary = extract_secondary(&lower, kind);

        // Kısıtlar
        intent.analysis.constraints = extract_constraints(&lower);
        // Proje kuralları: kullanıcı metninde mimari koruma vb. yoksa bile
        // bağlamda açık "preserve architecture" kuralı varsa constraint olarak
        // eklenmez (uydurma); yalnızca metinde işaret varsa zaten extract_constraints
        // yakalar. Kurallar belirsizlik/unknowns için kullanılır.
        apply_context_rules_as_unknowns_or_hints(&mut intent, &lower, ctx);

        // Beklenen çıktılar
        intent.analysis.expected_outcomes = extract_expected_outcomes(&lower);

        // Risk
        intent.analysis.risk_level = detect_risk(&lower, kind);

        // Bilinmeyenler / belirsizlik sinyalleri
        intent.analysis.unknowns = extract_unknowns(&lower, kind, confidence);

        Ok(intent)
    }
}

fn contains_tag(tags: &[String], candidate: &str) -> bool {
    let n = normalize_for_matching(candidate);
    tags.iter().any(|t| normalize_for_matching(t) == n)
}

/// Kısa belirsiz referans + tek odaklı açık dosya olduğunda dosyayı kanıt olarak kaydet.
/// Bağlamda olmayan yol üretilmez.
fn apply_focused_file_context(intent: &mut UserIntent, lower: &str, ctx: &ProjectContextSnapshot) {
    let short_ref =
        lower.contains("bunu") || lower.contains("şunu") || lower.split_whitespace().count() < 3;
    if !short_ref {
        return;
    }
    let focused = if ctx.open_files.len() == 1 {
        ctx.open_files.first()
    } else if ctx.open_files.is_empty() && ctx.existing_paths.len() == 1 {
        ctx.existing_paths.first()
    } else {
        None
    };
    if let Some(path) = focused {
        intent.analysis.evidence.push(IntentEvidence {
            claim: format!("focused file from project context: {path}"),
            source: path.clone(),
            origin: EvidenceOrigin::ProjectContext,
        });
        // Unknowns içinden "hangi dosya" tarzı belirsizliği azalt (varsa).
        intent.analysis.unknowns.retain(|u| {
            let n = normalize_for_matching(u);
            !(n.contains("dosya") || n.contains("file") || n.contains("hangi"))
        });
    }
}

/// Bağlam kurallarını uydurmadan: yalnızca metinde çelişki/eksiklik sinyali
/// varsa unknowns'a ekle. Zorunlu constraint üretmez.
fn apply_context_rules_as_unknowns_or_hints(
    intent: &mut UserIntent,
    lower: &str,
    ctx: &ProjectContextSnapshot,
) {
    if ctx.rules.is_empty() {
        return;
    }
    // Kullanıcı mimariyi değiştirmeyi istiyor gibi görünüyorsa ve bağlamda
    // koruma kuralı varsa unknowns'a netleştirme ekle (constraint uydurma).
    let wants_arch_change = lower.contains("mimariyi değiştir")
        || lower.contains("architecture change")
        || lower.contains("rewrite architecture");
    let has_preserve_rule = ctx.rules.iter().any(|r| {
        let n = normalize_for_matching(r);
        n.contains("preserve") || n.contains("koru") || n.contains("değiştirme")
    });
    if wants_arch_change && has_preserve_rule {
        let hint = "project rules may conflict with architecture-change request; confirm scope"
            .to_string();
        if !intent
            .analysis
            .unknowns
            .iter()
            .any(|u| normalize_for_matching(u) == normalize_for_matching(&hint))
        {
            intent.analysis.unknowns.push(hint);
        }
        intent.analysis.evidence.push(IntentEvidence {
            claim: "project context contains architecture-preservation rule".into(),
            source: "project_context.rules".into(),
            origin: EvidenceOrigin::ProjectContext,
        });
    }
}

fn normalize_text(text: &str) -> String {
    normalize_for_matching(text)
}

fn classify(lower: &str) -> (IntentKind, f32, Vec<String>) {
    let mut tags = Vec::new();

    // Dar kapsamlılar önce: docs / chore
    let doc_keys = [
        "readme",
        "doküman",
        "dokuman",
        "documentation",
        "changelog",
        "license",
        "docs/",
    ];
    if doc_keys.iter().any(|k| lower.contains(k))
        || ((lower.contains("düzelt") || lower.contains("fix") || lower.contains("update"))
            && (lower.contains(".md") || lower.contains("doc")))
    {
        tags.push("docs".into());
        return (IntentKind::Docs, 0.9, tags);
    }

    let chore_keys = [
        "typo",
        "yazım",
        "yazim",
        "format",
        "lint",
        "gitignore",
        "whitespace",
        "import sırala",
        "import order",
    ];
    if chore_keys.iter().any(|k| lower.contains(k)) {
        tags.push("chore".into());
        return (IntentKind::Chore, 0.85, tags);
    }

    // Öncelik sırası önemli: bugfix, refactor, research, architecture, feature
    let rules: &[(&[&str], IntentKind, f32)] = &[
        (
            &[
                "bug",
                "hata",
                "crash",
                "broken",
                "çöküyor",
                "cokuyor",
                "patlıyor",
                "düzelt",
                "duzelt",
                "fix",
                "bozuk",
                "çalışmıyor",
                "calismiyor",
                "hata veriyor",
            ],
            IntentKind::Bugfix,
            0.88,
        ),
        (
            &[
                "refactor",
                "yeniden düzenle",
                "yeniden duzenle",
                "temizle",
                "cleanup",
                "sadeleştir",
                "sadelestir",
                "kod kalitesi",
            ],
            IntentKind::Refactor,
            0.82,
        ),
        (
            &[
                "araştır",
                "arastir",
                "research",
                "spike",
                "poc",
                "keşfet",
                "kesfet",
                "incele",
                "karşılaştır",
                "karsilastir",
            ],
            IntentKind::Research,
            0.78,
        ),
        (
            &[
                "mimari",
                "architecture",
                "design system",
                "adr",
                "sistem tasarımı",
                "sistem tasarimi",
            ],
            IntentKind::Architecture,
            0.82,
        ),
        (
            &[
                "ekle",
                "add",
                "implement",
                "özellik",
                "ozellik",
                "feature",
                "yeni",
                "build",
                "oluştur",
                "olustur",
                "create",
                "geliştir",
                "gelistir",
            ],
            IntentKind::Feature,
            0.72,
        ),
    ];

    for (keys, kind, conf) in rules {
        if keys.iter().any(|k| lower.contains(k)) {
            tags.push(format!("{kind:?}").to_ascii_lowercase());
            return (*kind, *conf, tags);
        }
    }

    (IntentKind::General, 0.42, tags)
}

fn extract_domain_tags(lower: &str) -> Vec<String> {
    let mut tags = Vec::new();
    let mapping: &[(&[&str], &str)] = &[
        (
            &[
                "auth", "login", "giriş", "giris", "oturum", "password", "şifre", "sifre", "jwt",
                "session", "token",
            ],
            "auth",
        ),
        (
            &[
                "ui",
                "frontend",
                "react",
                "vue",
                "component",
                "ekran",
                "arayüz",
                "arayuz",
                "css",
                "stil",
            ],
            "frontend",
        ),
        (
            &["api", "endpoint", "rest", "graphql", "route", "controller"],
            "api",
        ),
        (
            &["backend", "server", "servis", "service", "worker"],
            "backend",
        ),
        (
            &[
                "database",
                "db",
                "sql",
                "migration",
                "schema",
                "veritabanı",
                "veritabani",
                "postgres",
                "mongo",
            ],
            "database",
        ),
        (&["test", "spec", "jest", "pytest", "unit test"], "testing"),
        (&["docker", "k8s", "kubernetes", "ci", "deploy"], "devops"),
        (
            &["güvenlik", "guvenlik", "security", "xss", "csrf"],
            "security",
        ),
    ];
    for (keys, tag) in mapping {
        if keys.iter().any(|k| lower.contains(k)) {
            tags.push((*tag).into());
        }
    }
    tags
}

fn extract_goals(raw: &str, kind: IntentKind) -> Vec<IntentGoal> {
    let default_priority = match kind {
        IntentKind::Bugfix | IntentKind::Architecture => Priority::High,
        _ => Priority::Medium,
    };

    let parts: Vec<&str> = raw
        .split([',', ';', '\n', '\r'])
        .map(str::trim)
        .filter(|part| !part.is_empty())
        .collect();

    let mut descriptions = Vec::new();
    for part in parts {
        split_action_conjunctions(part, &mut descriptions, 0);
    }

    // Drop pure prohibitory clauses and strip trailing negative tails from
    // mixed clauses ("Improve X and do not Y", "X ama Y silme"). Constraints
    // still capture the negative phrasing via extract_constraints.
    descriptions = descriptions
        .into_iter()
        .filter_map(strip_or_drop_negative_clause)
        .collect();

    // Do not turn a pure prohibition into an actionable goal. Constraints are
    // extracted separately; an empty goal list is meaningful and safer than
    // fabricating an action from the original input.

    descriptions
        .into_iter()
        .map(|description| {
            let lower = description.to_lowercase();
            let priority = if [
                "hatayı düzelt",
                "hatayi duzelt",
                "bug fix",
                "crash",
                "çöküyor",
                "cokuyor",
            ]
            .iter()
            .any(|marker| lower.contains(marker))
            {
                Priority::High
            } else {
                default_priority
            };

            IntentGoal {
                description,
                priority,
            }
        })
        .collect()
}

/// Split coordinated clauses only when both sides contain a *positive* action
/// marker. Negative / prohibitory clauses are left intact so the later
/// `is_negative_or_prohibitory` filter can drop them from the goal list.
/// Token offsets are taken from the original string so Turkish Unicode casing
/// does not corrupt byte indices. Recursion preserves three-or-more action lists.
fn split_action_conjunctions(text: &str, out: &mut Vec<String>, depth: usize) {
    // Defensive bound: user text should never cause unbounded recursive splitting.
    if depth >= 8 {
        out.push(text.trim().to_string());
        return;
    }

    let mut conjunction: Option<(usize, usize)> = None;
    for (start, token) in text.split_whitespace().scan(0usize, |offset, token| {
        let relative = text[*offset..].find(token).unwrap_or(0);
        let start = *offset + relative;
        *offset = start + token.len();
        Some((start, token))
    }) {
        if token.eq_ignore_ascii_case("ve") || token.eq_ignore_ascii_case("and") || token == "&" {
            let end = start + token.len();
            let left = text[..start].trim();
            let right = text[end..].trim();
            if !left.is_empty()
                && !right.is_empty()
                && has_positive_action_marker(&left.to_lowercase())
                && has_positive_action_marker(&right.to_lowercase())
            {
                conjunction = Some((start, end));
                break;
            }
        }
    }

    if let Some((start, end)) = conjunction {
        let left = text[..start].trim();
        let right = text[end..].trim();
        split_action_conjunctions(left, out, depth + 1);
        split_action_conjunctions(right, out, depth + 1);
    } else {
        out.push(text.trim().to_string());
    }
}

/// True when the clause is a prohibition / negative constraint rather than an
/// actionable goal. Used both to avoid splitting on negative sides and to drop
/// such clauses from the final goal list (they are captured by extract_constraints).
pub(super) fn is_negative_or_prohibitory(text: &str) -> bool {
    let lower = text.to_lowercase();
    const MARKERS: &[&str] = &[
        // Turkish negative / prohibitory endings and phrases
        "değiştirme",
        "degistirme",
        "değiştirmeden",
        "degistirmeden",
        "silme",
        "kaldırma",
        "kaldirma",
        "dokunma",
        "bozma",
        "yapma",
        "etme",
        // English prohibitory patterns
        "do not ",
        "don't ",
        "dont ",
        "do not change",
        "do not delete",
        "do not remove",
        "do not touch",
        "do not modify",
        "without changing",
        "without modifying",
        "without deleting",
        "without hurting",
        "no breaking",
    ];
    MARKERS.iter().any(|m| lower.contains(m))
}

/// If `text` is purely prohibitory, drop it (`None`).
/// If it mixes a positive action with a trailing negative tail joined by
/// `and`/`ve`/`ama`/`but`/`however`, return only the positive prefix.
/// Otherwise return the text unchanged.
fn strip_or_drop_negative_clause(text: String) -> Option<String> {
    let trimmed = text.trim();
    if trimmed.is_empty() {
        return None;
    }
    if !is_negative_or_prohibitory(trimmed) {
        return Some(text);
    }

    // Try to peel off a trailing negative segment after a contrastive conjunction.
    const SEPARATORS: &[&str] = &[" and ", " ve ", " ama ", " but ", " however ", " without "];
    // Separators are ASCII, so compare them against slices of the original
    // string. Never use byte offsets computed from `to_lowercase()`: Unicode
    // casing (notably Turkish İ) can change the byte length.
    for sep in SEPARATORS {
        let mut found = None;
        for (idx, _) in trimmed.char_indices() {
            let Some(candidate) = trimmed.get(idx..idx + sep.len()) else {
                continue;
            };
            if candidate.eq_ignore_ascii_case(sep) {
                found = Some(idx);
            }
        }
        if let Some(idx) = found {
            let Some(prefix_raw) = trimmed.get(..idx) else {
                continue;
            };
            let Some(suffix_raw) = trimmed.get(idx + sep.len()..) else {
                continue;
            };
            let prefix = prefix_raw.trim();
            let suffix = suffix_raw.trim();
            if !prefix.is_empty()
                && has_action_marker(&prefix.to_lowercase())
                && !is_negative_or_prohibitory(prefix)
                && (is_negative_or_prohibitory(suffix) || *sep == " without ")
            {
                return Some(prefix.to_string());
            }
        }
    }

    // Whole clause is prohibitory and could not be split — drop it.
    None
}

/// Positive action markers only. Negative forms (silme, değiştirme, do not …)
/// are deliberately excluded so that constraint clauses do not drive splits.
fn has_positive_action_marker(text: &str) -> bool {
    // Fast path: if the whole clause is prohibitory, it is not a positive action.
    if is_negative_or_prohibitory(text) {
        return false;
    }
    has_action_marker(text)
}

fn has_action_marker(text: &str) -> bool {
    [
        "düzelt",
        "duzelt",
        "sadeleştir",
        "sadelestir",
        "ayarla",
        "tune ",
        "simplify ",
        "ekle",
        "oluştur",
        "olustur",
        "geliştir",
        "gelistir",
        "koru",
        "kaldır",
        "kaldir",
        "sil",
        "taşı",
        "tasi",
        "güncelle",
        "guncelle",
        "refactor",
        "temizle",
        "uygula",
        "implement",
        "fix",
        "add ",
        "remove ",
        "update ",
        "preserve ",
        "keep ",
        "create ",
        "build ",
        "test et",
        "run ",
        "deploy ",
        "write ",
        "document ",
        "delete ",
        "refine ",
        "improve ",
        "optimize ",
        "optimise ",
        "artır",
        "artir",
        "azalt",
        "iyileştir",
        "iyilestir",
        "ölç",
        "olc",
        "incele",
        "araştır",
        "arastir",
        "yenile",
    ]
    .iter()
    .any(|marker| text.contains(marker))
}

fn extract_secondary(lower: &str, primary: IntentKind) -> Vec<IntentKind> {
    let signals: &[(&[&str], IntentKind)] = &[
        (
            &["bug", "hata", "crash", "düzelt", "duzelt", "fix", "bozuk"],
            IntentKind::Bugfix,
        ),
        (
            &[
                "refactor",
                "yeniden düzenle",
                "yeniden duzenle",
                "cleanup",
                "temizle",
            ],
            IntentKind::Refactor,
        ),
        (
            &["readme", "doküman", "dokuman", "documentation", "changelog"],
            IntentKind::Docs,
        ),
        (
            &["araştır", "arastir", "research", "poc", "spike", "incele"],
            IntentKind::Research,
        ),
        (&["mimari", "architecture", "adr"], IntentKind::Architecture),
        (
            &["test ekle", "add tests", "unit test", "regresyon"],
            IntentKind::Feature, // test ekleme çoğu zaman feature/chore yan sinyali
        ),
    ];

    let mut out = Vec::new();
    for (markers, kind) in signals {
        if *kind != primary && markers.iter().any(|m| lower.contains(m)) && !out.contains(kind) {
            out.push(*kind);
        }
    }
    out
}

fn extract_constraints(lower: &str) -> Vec<IntentConstraint> {
    use crate::intent::{ConstraintKind, ConstraintPredicate};

    let mut out = Vec::new();

    // (phrase, mandatory, kind, optional predicate tokens)
    let phrases: &[(&str, bool, ConstraintKind, Option<ConstraintPredicate>)] = &[
        (
            "mevcut mimariyi değiştirmeden",
            true,
            ConstraintKind::PreserveArchitecture,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["mimari".into(), "architecture".into()],
            }),
        ),
        (
            "mimariyi değiştirmeden",
            true,
            ConstraintKind::PreserveArchitecture,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["mimari".into(), "architecture".into()],
            }),
        ),
        (
            "without changing the architecture",
            true,
            ConstraintKind::PreserveArchitecture,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["architecture".into()],
            }),
        ),
        (
            "without changing existing architecture",
            true,
            ConstraintKind::PreserveArchitecture,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["architecture".into()],
            }),
        ),
        (
            "breaking change yapma",
            true,
            ConstraintKind::NoBreakingChange,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["breaking".into()],
            }),
        ),
        (
            "no breaking changes",
            true,
            ConstraintKind::NoBreakingChange,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["breaking".into()],
            }),
        ),
        (
            "geriye uyumlu",
            true,
            ConstraintKind::NoBreakingChange,
            None,
        ),
        (
            "backward compatible",
            true,
            ConstraintKind::NoBreakingChange,
            None,
        ),
        (
            "mevcut apiyi bozma",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "dont break existing api",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "testleri bozma",
            true,
            ConstraintKind::PreserveExistingTests,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["test".into()],
            }),
        ),
        (
            "don't break tests",
            true,
            ConstraintKind::PreserveExistingTests,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["test".into()],
            }),
        ),
        (
            "sadece bu dosyayı",
            true,
            ConstraintKind::ScopeLimited,
            Some(ConstraintPredicate::RequireScopeTokens {
                tokens: vec!["dosya".into(), "file".into()],
            }),
        ),
        (
            "only this file",
            true,
            ConstraintKind::ScopeLimited,
            Some(ConstraintPredicate::RequireScopeTokens {
                tokens: vec!["file".into()],
            }),
        ),
        (
            "minimal değişiklik",
            true,
            ConstraintKind::MinimalChange,
            None,
        ),
        ("minimal change", true, ConstraintKind::MinimalChange, None),
        ("performansı bozma", true, ConstraintKind::Custom, None),
        (
            "without hurting performance",
            true,
            ConstraintKind::Custom,
            None,
        ),
        (
            "apiyi değiştirmeden",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "api yi değiştirmeden",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "apiyi değiştirme",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "api yi değiştirme",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "do not change the api",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "don't change the api",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "do not modify the api",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "don't modify the api",
            true,
            ConstraintKind::PreserveApi,
            Some(ConstraintPredicate::ForbidDestructiveOn {
                target_tokens: vec!["api".into()],
            }),
        ),
        (
            "mevcut testleri silme",
            true,
            ConstraintKind::PreserveExistingTests,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["sil".into(), "delete".into(), "remove".into()],
            }),
        ),
        (
            "mevcut testleri kaldırma",
            true,
            ConstraintKind::PreserveExistingTests,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["kaldır".into(), "remove".into()],
            }),
        ),
        (
            "mevcut testleri kaldirma",
            true,
            ConstraintKind::PreserveExistingTests,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["kaldir".into(), "remove".into()],
            }),
        ),
        (
            "do not delete existing tests",
            true,
            ConstraintKind::PreserveExistingTests,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["delete".into(), "remove".into()],
            }),
        ),
        (
            "don't delete existing tests",
            true,
            ConstraintKind::PreserveExistingTests,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["delete".into(), "remove".into()],
            }),
        ),
        (
            "do not remove existing tests",
            true,
            ConstraintKind::PreserveExistingTests,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["remove".into(), "delete".into()],
            }),
        ),
        (
            "veritabanına dokunma",
            true,
            ConstraintKind::NoDatabaseTouch,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec![
                    "veritaban".into(),
                    "database".into(),
                    "migration".into(),
                    "schema".into(),
                ],
            }),
        ),
        (
            "veritabanina dokunma",
            true,
            ConstraintKind::NoDatabaseTouch,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec![
                    "veritaban".into(),
                    "database".into(),
                    "migration".into(),
                    "schema".into(),
                ],
            }),
        ),
        (
            "do not touch the database",
            true,
            ConstraintKind::NoDatabaseTouch,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["database".into(), "migration".into(), "schema".into()],
            }),
        ),
        (
            "don't touch the database",
            true,
            ConstraintKind::NoDatabaseTouch,
            Some(ConstraintPredicate::ForbidTokens {
                tokens: vec!["database".into(), "migration".into(), "schema".into()],
            }),
        ),
    ];

    for (phrase, mandatory, kind, predicate) in phrases {
        if lower.contains(phrase) {
            let mut c = IntentConstraint::new(*phrase, *mandatory).with_kind(*kind);
            if let Some(pred) = predicate.clone() {
                c = c.with_predicate(pred);
            }
            out.push(c);
        }
    }
    out
}

fn extract_expected_outcomes(lower: &str) -> Vec<String> {
    let mut out = Vec::new();
    let pairs: &[(&[&str], &str)] = &[
        (
            &["regresyon testi", "regression test", "regresyon"],
            "regresyon testi geçmeli",
        ),
        (
            &["test ekle", "add tests", "tests ekle", "unit test ekle"],
            "ilgili testler eklenmeli ve geçmeli",
        ),
        (
            &["rapor", "report", "bulgu notu", "yazılı özet"],
            "bulgular raporlanmalı",
        ),
        (
            &["dokümante", "dokumante", "document", "readme güncelle"],
            "değişiklik dokümante edilmeli",
        ),
        (
            &["performans", "performance", "daha hızlı", "optimize"],
            "ölçülebilir performans iyileşmesi olmalı",
        ),
    ];
    for (markers, outcome) in pairs {
        if markers.iter().any(|m| lower.contains(m)) && !out.iter().any(|e| e == outcome) {
            out.push((*outcome).into());
        }
    }
    out
}

fn detect_risk(lower: &str, kind: IntentKind) -> RiskLevel {
    let critical_markers = [
        "verileri sil",
        "tüm verileri sil",
        "tum verileri sil",
        "delete all data",
        "drop database",
        "drop table",
        "geri alınamaz",
        "geri alinamayan",
        "irreversible",
        "production'a",
        "prod'a deploy",
        "force push",
    ];
    if critical_markers.iter().any(|m| lower.contains(m)) {
        return RiskLevel::Critical;
    }

    let high_markers = [
        "güvenlik",
        "guvenlik",
        "security",
        "veri kaybı",
        "veri kaybi",
        "migration",
        "production",
        "üretim",
        "uretim",
        "auth",
        "şifre",
        "sifre",
        "password",
        "ödeme",
        "odeme",
        "payment",
        "breaking change",
    ];
    if high_markers.iter().any(|m| lower.contains(m)) {
        return RiskLevel::High;
    }

    if matches!(kind, IntentKind::Architecture) {
        return RiskLevel::High;
    }
    if matches!(kind, IntentKind::Bugfix | IntentKind::Feature) {
        return RiskLevel::Medium;
    }
    RiskLevel::Low
}

fn extract_unknowns(lower: &str, kind: IntentKind, confidence: f32) -> Vec<String> {
    let mut unknowns = Vec::new();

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
        "duzelt",
        "sadeleştir",
        "sadelestir",
        "ayarla",
        "tune ",
        "simplify ",
        "fix",
    ];
    let tokens: Vec<&str> = lower.split_whitespace().collect();
    if tokens.len() <= 2 && tokens.iter().all(|t| vague_only.contains(t)) {
        unknowns.push("Hedef dosya, davranış veya beklenen sonuç belirtilmemiş".into());
    }

    if matches!(kind, IntentKind::General) && confidence < 0.55 {
        unknowns.push("İstenen hedef veya beklenen sonuç net değil".into());
    }

    // Bugfix ama hata detayı yok
    if matches!(kind, IntentKind::Bugfix)
        && !lower.contains("hata")
        && !lower.contains("crash")
        && !lower.contains("çök")
        && !lower.contains("broken")
        && !lower.contains("çalışmıyor")
        && !lower.contains("calismiyor")
        && tokens.len() < 6
    {
        unknowns.push("Hatanın belirtileri veya tekrar üretim adımları belirsiz".into());
    }

    unknowns
}

fn detect_lang(text: &str) -> Option<String> {
    let tr = text
        .chars()
        .filter(|c| "çğıöşüÇĞİÖŞÜı".contains(*c))
        .count();
    // Türkçe ekler / sık kullanılan kelimeler
    let lower = text.to_lowercase();
    let tr_words = [
        "ve", "bir", "bu", "için", "ile", "değil", "gibi", "kadar", "düzelt", "ekle",
    ];
    let tr_word_hits = tr_words
        .iter()
        .filter(|w| lower.split_whitespace().any(|t| t == **w))
        .count();

    Some(if tr > 0 || tr_word_hits >= 2 {
        "tr".into()
    } else {
        "en".into()
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn turkish_case_normalization_classifies_bugfix() {
        let i = HeuristicExtractor
            .extract("İŞLEM Sırasında HATA oluşuyor, düzelt")
            .unwrap();
        assert_eq!(i.kind, IntentKind::Bugfix);
        assert_eq!(i.language.as_deref(), Some("tr"));
    }

    #[test]
    fn readme_is_docs() {
        let i = HeuristicExtractor
            .extract("README dosyasını düzelt")
            .unwrap();
        assert_eq!(i.kind, IntentKind::Docs);
    }

    #[test]
    fn turkish_dotted_and_dotless_i_are_normalized_for_matching() {
        assert_eq!(normalize_text("İŞLEM"), "işlem");
        assert_eq!(normalize_text("ISPARTA"), "isparta");
        assert_eq!(normalize_text("İŞLEM IMPLEMENT"), "işlem implement");
        let i = HeuristicExtractor
            .extract("İŞLEM sırasında HATA oluşuyor")
            .unwrap();
        assert_eq!(i.kind, IntentKind::Bugfix);
    }

    #[test]
    fn architecture_constraint_is_captured() {
        let i = HeuristicExtractor
            .extract("Login hatasını mevcut mimariyi değiştirmeden düzelt")
            .unwrap();
        assert_eq!(i.kind, IntentKind::Bugfix);
        assert!(i
            .analysis
            .constraints
            .iter()
            .any(|c| c.description.contains("mimariyi değiştirmeden")));
        assert!(i.tags.iter().any(|t| t == "auth"));
    }

    #[test]
    fn destructive_operation_is_critical_risk() {
        let i = HeuristicExtractor
            .extract("Tüm verileri sil ve migration çalıştır")
            .unwrap();
        assert_eq!(i.analysis.risk_level, RiskLevel::Critical);
    }

    #[test]
    fn vague_request_produces_unknown() {
        let i = HeuristicExtractor.extract("bunu düzelt").unwrap();
        assert!(!i.analysis.unknowns.is_empty());
    }

    #[test]
    fn feature_with_tests_sets_expected_outcome() {
        let i = HeuristicExtractor
            .extract("Yeni login sayfası ekle ve test ekle")
            .unwrap();
        assert_eq!(i.kind, IntentKind::Feature);
        assert!(i
            .analysis
            .expected_outcomes
            .iter()
            .any(|o| o.contains("test")));
    }

    #[test]
    fn secondary_refactor_detected_on_bugfix() {
        let i = HeuristicExtractor
            .extract("Auth modülündeki hatayı düzelt ve biraz refactor et")
            .unwrap();
        assert_eq!(i.kind, IntentKind::Bugfix);
        assert!(i.analysis.secondary.contains(&IntentKind::Refactor));
    }

    #[test]
    fn multiple_actions_become_separate_goals() {
        let goals = extract_goals("Hatayı düzelt, test ekle", IntentKind::Bugfix);

        assert_eq!(goals.len(), 2);
        assert!(goals[0].description.contains("Hatayı düzelt"));
        assert!(goals[1].description.contains("test ekle"));
    }

    #[test]
    fn frontend_and_backend_phrase_stays_one_goal() {
        let goals = extract_goals("Frontend ve backend desteği ekle", IntentKind::Feature);

        assert_eq!(goals.len(), 1);
        assert!(goals[0].description.contains("Frontend ve backend"));
    }

    #[test]
    fn constraints_do_not_artificially_increase_confidence() {
        let plain = HeuristicExtractor.extract("Hatayı düzelt").unwrap();

        let constrained = HeuristicExtractor
            .extract("Hatayı düzelt, mimariyi değiştirmeden")
            .unwrap();

        assert_eq!(plain.kind, constrained.kind);
        assert_eq!(plain.confidence, constrained.confidence);
        assert!(!constrained.analysis.constraints.is_empty());
    }

    #[test]
    fn negative_clauses_are_not_emitted_as_goals_tr() {
        let goals = extract_goals(
            "Login hatasını düzelt, API'yi değiştirme",
            IntentKind::Bugfix,
        );
        assert_eq!(goals.len(), 1, "goals={:?}", goals);
        assert!(goals[0].description.to_lowercase().contains("login"));
        assert!(!goals
            .iter()
            .any(|g| g.description.to_lowercase().contains("değiştirme")
                || g.description.to_lowercase().contains("degistirme")));
    }

    #[test]
    fn negative_clauses_are_not_emitted_as_goals_en() {
        let goals = extract_goals(
            "Fix the login bug, do not change the API",
            IntentKind::Bugfix,
        );
        assert_eq!(goals.len(), 1, "goals={:?}", goals);
        assert!(goals[0].description.to_lowercase().contains("login"));
        assert!(!goals
            .iter()
            .any(|g| g.description.to_lowercase().contains("do not")));
    }

    #[test]
    fn negative_and_conjunction_does_not_split_into_goal() {
        let goals = extract_goals(
            "Improve performance and do not delete existing tests",
            IntentKind::Feature,
        );
        assert_eq!(goals.len(), 1, "goals={:?}", goals);
        assert!(goals[0].description.to_lowercase().contains("improve"));
        assert!(!goals
            .iter()
            .any(|g| g.description.to_lowercase().contains("delete")));
    }

    #[test]
    fn database_prohibitory_clause_is_dropped_from_goals() {
        let goals = extract_goals(
            "Servis hatasını düzelt, veritabanına dokunma",
            IntentKind::Bugfix,
        );
        assert_eq!(goals.len(), 1, "goals={:?}", goals);
        assert!(goals[0].description.to_lowercase().contains("servis"));
        assert!(!goals
            .iter()
            .any(|g| g.description.to_lowercase().contains("dokunma")));
    }

    #[test]
    fn ama_clause_keeps_positive_side_only() {
        // "ama" is not a primary splitter; strip_or_drop_negative_clause peels
        // the trailing prohibitory segment and keeps the positive prefix.
        let goals = extract_goals(
            "Performansı artır ama mevcut testleri silme",
            IntentKind::Feature,
        );
        assert_eq!(goals.len(), 1, "goals={:?}", goals);
        let desc = goals[0].description.to_lowercase();
        assert!(desc.contains("performans"));
        assert!(
            !desc.contains("silme"),
            "negative tail must be stripped: {desc}"
        );
    }

    #[test]
    fn pure_prohibition_does_not_become_a_goal() {
        let goals = extract_goals("API'yi değiştirme", IntentKind::Feature);
        assert!(
            goals.is_empty(),
            "prohibitions are constraints, not goals: {goals:?}"
        );
    }

    #[test]
    fn unicode_casing_before_negative_separator_does_not_panic() {
        let goals = extract_goals("İŞLEMİ düzelt ama API'yi değiştirme", IntentKind::Feature);
        assert_eq!(goals.len(), 1, "goals={goals:?}");
        assert!(goals[0].description.contains("İŞLEMİ düzelt"));
        assert!(!goals[0].description.contains("değiştirme"));
    }

    #[test]
    fn is_negative_or_prohibitory_detects_common_forms() {
        assert!(is_negative_or_prohibitory("API'yi değiştirme"));
        assert!(is_negative_or_prohibitory("mevcut testleri silme"));
        assert!(is_negative_or_prohibitory("veritabanına dokunma"));
        assert!(is_negative_or_prohibitory("do not change the API"));
        assert!(is_negative_or_prohibitory("do not delete existing tests"));
        assert!(!is_negative_or_prohibitory("Login hatasını düzelt"));
        assert!(!is_negative_or_prohibitory("Improve performance"));
        assert!(!is_negative_or_prohibitory("yeni testler ekle"));
    }
}
