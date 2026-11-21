// ============================================================
// bridge/api/problems.rs
//
// "Problems" paneli kaynağı: yerleşik söz dizimi denetimi (sunucusuz) + varsa
// LSP önbelleği. Mantık `mekanzeka_workspace::Workspace::problems_for` içindedir.
// ============================================================

use std::sync::Arc;

use mekanzeka_workspace::{Diagnostic, DiagnosticSeverity, Workspace};

use crate::bridge::api::error::require_runtime;
use crate::bridge::files::friendly_error;
use crate::bridge::types::ProblemDto;

fn ws() -> Result<Arc<Workspace>, String> {
    let rt = require_runtime()?;
    rt.workspace
        .clone()
        .ok_or_else(|| "Çalışma alanı açılamadı.".to_string())
}

fn severity_name(s: DiagnosticSeverity) -> &'static str {
    match s {
        DiagnosticSeverity::Error => "error",
        DiagnosticSeverity::Warning => "warning",
        DiagnosticSeverity::Information => "info",
        DiagnosticSeverity::Hint => "hint",
    }
}

fn to_dto(d: Diagnostic) -> ProblemDto {
    ProblemDto {
        path: d.path,
        line: d.range.start_line + 1,
        column: d.range.start_column + 1,
        end_line: d.range.end_line + 1,
        end_column: d.range.end_column + 1,
        severity: severity_name(d.severity).to_string(),
        message: d.message,
        source: d.source,
        code: d.code,
    }
}

/// Bir dosyanın sorunları (1 tabanlı satır/sütun). Metin olmayan dosyada boş.
pub fn workspace_problems(path: String) -> Result<Vec<ProblemDto>, String> {
    let diags = ws()?.problems_for(&path).map_err(friendly_error)?;
    Ok(diags.into_iter().map(to_dto).collect())
}

/// Henüz kaydedilmemiş editör metni için sorunlar (diske dokunmaz). Yazarken
/// anlık geri bildirim içindir; yalnızca yerleşik denetim çalışır. Çok büyük
/// metinlerde boş döner.
pub fn workspace_problems_text(path: String, content: String) -> Vec<ProblemDto> {
    if content.len() > mekanzeka_workspace::LINT_MAX_BYTES {
        return Vec::new();
    }
    mekanzeka_workspace::lint::check(&path, &content)
        .into_iter()
        .map(to_dto)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use mekanzeka_workspace::TextRange;

    #[test]
    fn dto_positions_are_one_based() {
        let d = Diagnostic {
            path: "a.rs".into(),
            range: TextRange {
                start_line: 0,
                start_column: 4,
                end_line: 0,
                end_column: 5,
            },
            severity: DiagnosticSeverity::Warning,
            code: Some("x".into()),
            source: None,
            message: "m".into(),
        };
        let p = to_dto(d);
        assert_eq!((p.line, p.column, p.end_column), (1, 5, 6));
        assert_eq!(p.severity, "warning");
    }

    #[test]
    fn buffer_lint_needs_no_workspace_and_is_bounded() {
        let bad = workspace_problems_text("a.json".into(), "{\"a\": 1,}".into());
        assert_eq!(bad.len(), 1);
        assert_eq!(bad[0].line, 1);
        assert!(workspace_problems_text("a.json".into(), "{}".into()).is_empty());
        let huge = "(".repeat(mekanzeka_workspace::LINT_MAX_BYTES + 1);
        assert!(workspace_problems_text("a.rs".into(), huge).is_empty());
    }
}
