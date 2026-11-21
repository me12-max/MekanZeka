// ============================================================
// bridge/api/agent_changes.rs
//
// Agent'ın workspace araçlarıyla yaptığı dosya değişiklikleri: önce/sonra
// içerik (diff için) ve güvenli geri alma. Mantık
// `agents::tools::change_journal` içindedir; burası ince sarmalayıcıdır.
//
// Güvenlik: geri alma yalnızca dosya hâlâ agent'ın bıraktığı içerikteyse
// çalışır (kullanıcının sonraki düzenlemesini ezmez) ve yolları `Workspace`
// doğrular (kök dışına çıkış / `.git` koruması).
// ============================================================

use std::sync::Arc;

use mekanzeka_workspace::{Workspace, WorkspaceToolRequest, WorkspaceToolResponse};

use crate::agents::tools::change_journal::{
    self, ChangeKind, ChangeRecord, RevertAction, RevertProbe, plan_revert,
};
use crate::bridge::api::error::require_runtime;
use crate::bridge::files::friendly_error;
use crate::bridge::types::AgentChangeDto;

/// Tek çağrıda dönecek en fazla kayıt.
const MAX_LIMIT: usize = 200;
/// Geri alma sırasında şimdiki içeriği karşılaştırmak için okuma sınırı.
const PROBE_READ_BYTES: usize = 2 * 1024 * 1024;

fn ws() -> Result<Arc<Workspace>, String> {
    let rt = require_runtime()?;
    rt.workspace
        .clone()
        .ok_or_else(|| "Çalışma alanı açılamadı.".to_string())
}

fn to_dto(r: ChangeRecord) -> AgentChangeDto {
    let revertible = r.is_revertible();
    let from_path = match &r.kind {
        ChangeKind::Renamed { from } => Some(from.clone()),
        _ => None,
    };
    AgentChangeDto {
        seq: r.seq,
        ts_ms: r.ts_ms,
        tool: r.tool,
        path: r.path,
        kind: r.kind.label().to_string(),
        from_path,
        before: r.before,
        after: r.after,
        clipped: r.clipped,
        reverted: r.reverted,
        revertible,
    }
}

/// Agent değişiklikleri, EN YENİ önce. `path` verilirse yalnızca o dosya.
pub fn agent_changes(path: Option<String>, limit: usize) -> Result<Vec<AgentChangeDto>, String> {
    let limit = limit.clamp(1, MAX_LIMIT);
    let records = change_journal::global().list(path.as_deref(), limit);
    Ok(records.into_iter().map(to_dto).collect())
}

fn probe(ws: &Workspace, rec: &ChangeRecord) -> RevertProbe {
    let exists = |p: &str| matches!(ws.file_metadata(p), Ok(Some(_)));
    let text = match ws.execute_tool(WorkspaceToolRequest::ReadFile {
        path: rec.path.clone(),
        max_bytes: Some(PROBE_READ_BYTES),
    }) {
        Ok(WorkspaceToolResponse::File(doc)) => Some(doc.content),
        _ => None,
    };
    RevertProbe {
        exists: exists(&rec.path),
        text,
        from_exists: match &rec.kind {
            ChangeKind::Renamed { from } => exists(from),
            _ => false,
        },
    }
}

/// Kaydı geri al. Dosya agent'tan sonra değiştiyse hata döner, hiçbir şey yazmaz.
pub fn agent_revert_change(seq: u64) -> Result<(), String> {
    let ws = ws()?;
    let rec = change_journal::global().get(seq).cloned().ok_or_else(|| {
        "Değişiklik kaydı bulunamadı (günlük sınırı aşılmış olabilir).".to_string()
    })?;
    let action = plan_revert(&rec, &probe(&ws, &rec))?;
    match action {
        RevertAction::Write { path, content } => {
            ws.execute_tool(WorkspaceToolRequest::WriteFile {
                path,
                content,
                expected_version: None,
            })
            .map_err(friendly_error)?;
        }
        RevertAction::Delete { path } => {
            ws.execute_tool(WorkspaceToolRequest::Delete { path })
                .map_err(friendly_error)?;
        }
        RevertAction::Rename { from, to } => {
            ws.execute_tool(WorkspaceToolRequest::Rename { from, to })
                .map_err(friendly_error)?;
        }
    }
    change_journal::global().mark_reverted(seq);
    tracing::info!(seq, path = %rec.path, tool = %rec.tool, "agent değişikliği geri alındı");
    Ok(())
}
