// ============================================================
// bridge/api/intent.rs
//
// Kullanıcı hedefi göndermeden önce sezgisel niyet özeti. Mantık
// `agents::planning::intent_advice` içindedir; burası ince sarmalayıcıdır.
//
// Güvenlik: yalnızca ipucu. Hata/panik/boş hedefte `None` döner ve arayüz
// hedefi olduğu gibi gönderir (fail-open); hiçbir yetki kararı vermez.
// ============================================================

use crate::agents::planning::intent_advice::{advise, risk_label};
use crate::bridge::types::IntentPreviewDto;

/// Hedefin niyet özeti. Analiz edilemezse (boş/panik) `None`. Arayüz kartı her
/// çözümlenen hedef için gösterir; ne anlaşıldığını görmek şeffaflık sağlar.
pub fn intent_preview(objective: String) -> Option<IntentPreviewDto> {
    let a = advise(&objective)?;
    Some(IntentPreviewDto {
        kind: format!("{:?}", a.kind),
        risk: risk_label(a.risk).to_string(),
        goals: a.goals,
        constraints: a.constraints,
        question: a.question,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn empty_objective_has_no_preview() {
        assert!(intent_preview(String::new()).is_none());
        assert!(intent_preview("  \n".into()).is_none());
    }

    #[test]
    fn preview_never_panics_on_odd_input() {
        for s in ["yap", "🙂 ünïcödé", "a\0b", &"x".repeat(20_000)] {
            let _ = intent_preview(s.to_string());
        }
    }
}
