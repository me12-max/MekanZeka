// ============================================================
// src/agents/planning/run_summary.rs
//
// Agent planlayıcıdan karar alamayıp DURDUĞUNDA kullanıcıya gösterilen
// mesaj: hangi adımlar yapıldı (✓/✗) ve neden durdu. Eskiden yalnızca
// "N adım başarıyla çalıştı ama …" deniyordu; ne yapıldığı ve sebebin ne
// olduğu (ör. sağlayıcı istek sınırı) anlaşılmıyordu.
// ============================================================

use super::planner::StepRecord;

const MAX_LISTED: usize = 8;

fn label(r: &StepRecord) -> String {
    let base = match &r.tool_call {
        Some(c) => c.tool_name.clone(),
        None => r.step_name.clone(),
    };
    base.chars().take(32).collect()
}

/// "Adımlar: 1) gh_run_list ✓ 2) gh_run_log ✓ …" (son [`MAX_LISTED`] adım).
pub fn steps_line(history: &[StepRecord]) -> String {
    let skip = history.len().saturating_sub(MAX_LISTED);
    let mut parts: Vec<String> = history
        .iter()
        .enumerate()
        .skip(skip)
        .map(|(i, r)| {
            format!(
                "{}) {} {}",
                i + 1,
                label(r),
                if r.success { "✓" } else { "✗" }
            )
        })
        .collect();
    if skip > 0 {
        parts.insert(0, format!("(+{skip} önceki)"));
    }
    parts.join(" ")
}

/// Durma nedenini kullanıcıya yol gösterecek biçimde açıklar.
pub fn explain_reason(plan_error: &str) -> String {
    let low = plan_error.to_lowercase();
    if low.contains("rate limit") || low.contains("istek sınırı") {
        "AI sağlayıcı istek sınırına (rate limit) takıldı; otomatik bekleme de yetmedi. \
         1-2 dakika sonra \"devam et\" yaz; iş kaldığı yerden sürer."
            .to_string()
    } else if low.contains("bağlantı kurulamadı") || low.contains("zaman aşımı") {
        format!(
            "AI sağlayıcıya ulaşılamadı (ağ). Bağlantıyı kontrol edip \"devam et\" yaz. Ayrıntı: {plan_error}"
        )
    } else if plan_error.trim().is_empty() {
        "AI sağlayıcıdan sonraki adım için geçerli bir yanıt alınamadı.".to_string()
    } else {
        plan_error.trim().to_string()
    }
}

/// Planlayıcı, geçmişi olan bir çalıştırmada karar veremeyince gösterilen mesaj.
pub fn stop_message(history: &[StepRecord], plan_error: &str) -> String {
    let ok = history.iter().filter(|r| r.success).count();
    format!(
        "Durduruldu: {} adım çalıştı ({} başarılı, {} başarısız); hedefin bittiği doğrulanamadı.\n\
         Adımlar: {}\nNeden: {}",
        history.len(),
        ok,
        history.len() - ok,
        steps_line(history),
        explain_reason(plan_error)
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::agents::planning::ToolCall;

    fn rec(name: &str, tool: Option<&str>, success: bool) -> StepRecord {
        StepRecord {
            step_name: name.into(),
            success,
            output: String::new(),
            tool_call: tool.map(|t| ToolCall {
                tool_name: t.into(),
                arguments: vec![],
            }),
        }
    }

    #[test]
    fn lists_steps_with_marks() {
        let h = vec![rec("a", Some("gh_run_list"), true), rec("b", None, false)];
        assert_eq!(steps_line(&h), "1) gh_run_list ✓ 2) b ✗");
    }

    #[test]
    fn truncates_long_history() {
        let h: Vec<StepRecord> = (0..12).map(|i| rec(&format!("s{i}"), None, true)).collect();
        let l = steps_line(&h);
        assert!(l.starts_with("(+4 önceki)"), "{l}");
        assert!(l.contains("12) s11 ✓") && !l.contains("1) s0"));
    }

    #[test]
    fn explains_rate_limit_and_network() {
        assert!(explain_reason("AI isteği başarısız: rate limit exceeded").contains("devam et"));
        assert!(explain_reason("provider failure: Bağlantı kurulamadı — x").contains("ağ"));
        assert_eq!(explain_reason("garip hata"), "garip hata");
        assert!(!explain_reason("").is_empty());
    }

    #[test]
    fn message_has_counts_steps_and_reason() {
        let h = vec![
            rec("a", Some("gh_run_log"), true),
            rec("b", Some("gh_file_get"), false),
        ];
        let m = stop_message(&h, "rate limit exceeded");
        assert!(m.contains("2 adım") && m.contains("1 başarılı, 1 başarısız"));
        assert!(m.contains("gh_run_log ✓") && m.contains("gh_file_get ✗"));
        assert!(m.contains("Neden:") && m.contains("devam et"));
    }
}
