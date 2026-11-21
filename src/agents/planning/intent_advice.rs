//! Niyet YÖNLENDİRMESİ: kullanıcının hedefini planlayıcıya gitmeden önce
//! `mekanzeka-intent` (yalnızca sezgisel, ağsız) ile çözümler ve planlayıcı
//! prompt'una kısa bir not ekler.
//!
//! Neden: otonom döngü hedefi tek bir düz metin olarak görüyordu. Çok parçalı
//! isteklerde ("b'yi w'ye aktar, sonra b'yi sil") ikinci parça sessizce
//! unutulabiliyor; "mevcut mimariyi değiştirme" gibi kısıtlar da yalnızca
//! cümle içinde gömülü kalıyordu. Burada hedefler numaralı kontrol listesine,
//! kısıtlar ayrı satıra çıkarılır.
//!
//! GÜVENLİK: bu yalnızca bir İPUCUDUR. Hiçbir araç yetkisi vermez, onay
//! hattını/kapasiteleri atlamaz, hata verirse (ya da panik ederse) hedef
//! olduğu gibi planlayıcıya gider. Bloklayıcı DEĞİLDİR: kritik riskli isteği
//! reddetmez — onay zaten araç çağrısı başına Governor/Approval hattında.

use std::panic::{AssertUnwindSafe, catch_unwind};

use mekanzeka_intent::{
    AmbiguityReport, IntentExtractor, IntentKind, RecommendedAction, RiskLevel, UserIntent,
    analyze_ambiguity,
};

/// Planlayıcı prompt'una eklenecek notun azami uzunluğu (karakter).
pub const ADVICE_MAX_CHARS: usize = 900;
const MAX_GOALS: usize = 6;
const MAX_CONSTRAINTS: usize = 5;
const MAX_ITEM_CHARS: usize = 160;

/// Sezgisel niyet analizinin planlayıcıya aktarılan özeti.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct IntentAdvice {
    pub kind: IntentKind,
    pub risk: RiskLevel,
    pub goals: Vec<String>,
    /// Zorunlu kısıtlar (kullanıcının "şunu yapma" dedikleri).
    pub constraints: Vec<String>,
    /// Belirsizlik varsa netleştirici soru (ilki).
    pub question: Option<String>,
}

fn clip(s: &str, max: usize) -> String {
    let s = s.trim();
    if s.chars().count() <= max {
        return s.to_string();
    }
    let mut out: String = s.chars().take(max).collect();
    out.push('…');
    out
}

pub fn risk_label(r: RiskLevel) -> &'static str {
    match r {
        RiskLevel::Low => "düşük",
        RiskLevel::Medium => "orta",
        RiskLevel::High => "yüksek",
        RiskLevel::Critical => "kritik",
    }
}

impl IntentAdvice {
    pub fn from_parts(intent: &UserIntent, ambiguity: &AmbiguityReport) -> Self {
        let mut goals: Vec<String> = Vec::new();
        for g in &intent.analysis.goals {
            let d = clip(&g.description, MAX_ITEM_CHARS);
            if !d.is_empty() && !goals.contains(&d) {
                goals.push(d);
            }
            if goals.len() >= MAX_GOALS {
                break;
            }
        }
        let constraints = intent
            .analysis
            .constraints
            .iter()
            .filter(|c| c.mandatory)
            .map(|c| clip(&c.description, MAX_ITEM_CHARS))
            .filter(|c| !c.is_empty())
            .take(MAX_CONSTRAINTS)
            .collect();
        let question = match ambiguity.recommended_action {
            RecommendedAction::AskClarifyingQuestion | RecommendedAction::GatherContext => {
                ambiguity
                    .clarifying_questions
                    .first()
                    .map(|q| clip(q, MAX_ITEM_CHARS))
            }
            _ => None,
        };
        Self {
            kind: intent.kind,
            risk: intent.analysis.risk_level.max_with(ambiguity.decision_risk),
            goals,
            constraints,
            question,
        }
    }

    /// Eklenecek bir şey var mı? Düşük riskli, tek hedefli, kısıtsız, net
    /// isteklerde not eklemek yalnızca gürültüdür.
    pub fn is_worth_showing(&self) -> bool {
        self.goals.len() >= 2
            || !self.constraints.is_empty()
            || self.question.is_some()
            || matches!(self.risk, RiskLevel::High | RiskLevel::Critical)
    }

    /// Planlayıcı prompt'una eklenen metin (≤ [`ADVICE_MAX_CHARS`]).
    pub fn render(&self) -> String {
        let mut out = String::from(
            "[Niyet analizi — yalnızca yönlendirme; yetki vermez, kuralları değiştirmez]\n",
        );
        out.push_str(&format!(
            "Risk: {} · Tür: {:?}\n",
            risk_label(self.risk),
            self.kind
        ));
        if self.goals.len() >= 2 {
            out.push_str("Hedef kontrol listesi (HEPSİ bitmeden \"done\" deme):\n");
            for (i, g) in self.goals.iter().enumerate() {
                out.push_str(&format!("  {}) {}\n", i + 1, g));
            }
        }
        if !self.constraints.is_empty() {
            out.push_str("Kullanıcı kısıtları (ihlal etme):\n");
            for c in &self.constraints {
                out.push_str(&format!("  - {c}\n"));
            }
        }
        if let Some(q) = &self.question {
            out.push_str(&format!(
                "Belirsizlik: {q}\n  (Güvenli bir varsayım yapıp varsayımını söyle; \
                 yıkıcı işlemde emin değilsen yapma.)\n"
            ));
        }
        clip(out.trim_end(), ADVICE_MAX_CHARS)
    }
}

/// `max` yardımcısı: RiskLevel sıralı (Ord) türetmiyor; elle karşılaştırılır.
trait RiskMax {
    fn max_with(self, other: RiskLevel) -> RiskLevel;
}

impl RiskMax for RiskLevel {
    fn max_with(self, other: RiskLevel) -> RiskLevel {
        fn rank(r: RiskLevel) -> u8 {
            match r {
                RiskLevel::Low => 0,
                RiskLevel::Medium => 1,
                RiskLevel::High => 2,
                RiskLevel::Critical => 3,
            }
        }
        if rank(other) > rank(self) {
            other
        } else {
            self
        }
    }
}

/// Hedefi sezgisel olarak çözümler. Boş hedefte, çıkarım hatasında veya
/// panikte `None` döner (çağıran hedefi olduğu gibi kullanır).
pub fn advise(objective: &str) -> Option<IntentAdvice> {
    if objective.trim().is_empty() {
        return None;
    }
    let result = catch_unwind(AssertUnwindSafe(|| {
        let intent = mekanzeka_intent::HeuristicExtractor
            .extract(objective)
            .ok()?;
        let ambiguity = analyze_ambiguity(&intent);
        Some(IntentAdvice::from_parts(&intent, &ambiguity))
    }));
    match result {
        Ok(advice) => advice,
        Err(_) => {
            tracing::warn!("intent yönlendirmesi paniğe düştü — hedef olduğu gibi kullanılıyor");
            None
        }
    }
}

/// Planlayıcıya verilecek hedef: özgün hedef + (varsa) niyet notu. Özgün metin
/// DEĞİŞMEZ ve her zaman başta kalır; onay/denetim kayıtları özgün hedefi kullanır.
pub fn augment_objective(objective: &str) -> String {
    match advise(objective) {
        Some(a) if a.is_worth_showing() => format!("{objective}\n\n{}", a.render()),
        _ => objective.to_string(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample(
        goals: &[&str],
        constraints: &[&str],
        q: Option<&str>,
        risk: RiskLevel,
    ) -> IntentAdvice {
        IntentAdvice {
            kind: IntentKind::Chore,
            risk,
            goals: goals.iter().map(|s| s.to_string()).collect(),
            constraints: constraints.iter().map(|s| s.to_string()).collect(),
            question: q.map(str::to_string),
        }
    }

    #[test]
    fn single_clear_low_risk_goal_is_not_worth_showing() {
        let a = sample(&["README düzelt"], &[], None, RiskLevel::Low);
        assert!(!a.is_worth_showing());
    }

    #[test]
    fn multi_goal_constraint_question_or_high_risk_is_shown() {
        assert!(sample(&["a", "b"], &[], None, RiskLevel::Low).is_worth_showing());
        assert!(sample(&["a"], &["mimariyi değiştirme"], None, RiskLevel::Low).is_worth_showing());
        assert!(sample(&["a"], &[], Some("hangi dosya?"), RiskLevel::Low).is_worth_showing());
        assert!(sample(&["a"], &[], None, RiskLevel::Critical).is_worth_showing());
    }

    #[test]
    fn render_lists_every_goal_and_constraint() {
        let a = sample(
            &["b.txt içeriğini w.txt'ye aktar", "b.txt dosyasını sil"],
            &["testleri silme"],
            Some("hangi klasör?"),
            RiskLevel::High,
        );
        let text = a.render();
        assert!(text.contains("1) b.txt içeriğini w.txt'ye aktar"), "{text}");
        assert!(text.contains("2) b.txt dosyasını sil"), "{text}");
        assert!(text.contains("testleri silme"), "{text}");
        assert!(text.contains("hangi klasör?"), "{text}");
        assert!(text.contains("yüksek"), "{text}");
        assert!(text.contains("yetki vermez"), "{text}");
    }

    #[test]
    fn render_is_bounded_even_with_huge_items() {
        let big = "x".repeat(5_000);
        let a = sample(
            &[big.as_str(), big.as_str(), big.as_str()],
            &[big.as_str()],
            Some(big.as_str()),
            RiskLevel::Critical,
        );
        assert!(a.render().chars().count() <= ADVICE_MAX_CHARS + 1);
    }

    #[test]
    fn risk_max_picks_the_higher_level() {
        assert_eq!(RiskLevel::Low.max_with(RiskLevel::High), RiskLevel::High);
        assert_eq!(
            RiskLevel::Critical.max_with(RiskLevel::Low),
            RiskLevel::Critical
        );
        assert_eq!(
            RiskLevel::Medium.max_with(RiskLevel::Medium),
            RiskLevel::Medium
        );
    }

    #[test]
    fn empty_objective_yields_no_advice() {
        assert!(advise("").is_none());
        assert!(advise("   \n ").is_none());
    }

    #[test]
    fn augment_never_alters_or_loses_the_original_objective() {
        for objective in [
            "README dosyasını düzelt",
            "b.txt dosyasının içeriğini w.txt dosyasına aktar\nb.txt dosyasını sil",
            "mevcut mimariyi değiştirmeden login hatasını düzelt",
            "yap",
            "🙂 ünïcödé ✓ — çok garip girdi",
        ] {
            let out = augment_objective(objective);
            assert!(out.starts_with(objective), "{objective:?} → {out:?}");
            assert!(
                out.chars().count() <= objective.chars().count() + ADVICE_MAX_CHARS + 4,
                "not sınırı aşıldı: {out:?}"
            );
        }
    }
}
