// ============================================================
// bridge/api/audit.rs
//
// Audit log listeleme.
// ============================================================

use crate::bridge::api::error::require_runtime;
use crate::bridge::api::helpers::describe_audit_event;
use crate::bridge::types::{AuditAnchorResponse, AuditChainStatusResponse, AuditEventResponse};
use crate::logging::audit::AnchorCheck;

/// Denetim kayıtlarını listele. `execution_id` verilirse sadece o
/// execution'a ait kayıtlar döner, verilmezse hepsi (en yeni en sonda).
pub fn list_audit_events(execution_id: Option<String>) -> Result<Vec<AuditEventResponse>, String> {
    let rt = require_runtime()?;

    let events = match execution_id {
        Some(hex) => {
            let id =
                uuid::Uuid::parse_str(&hex).map_err(|e| format!("Geçersiz execution_id: {e}"))?;
            rt.audit_log.list_for_execution(id)
        }
        None => rt.audit_log.list(),
    };

    Ok(events
        .into_iter()
        .map(|e| {
            let (kind_label, summary) = describe_audit_event(&e.kind);
            AuditEventResponse {
                id: e.id.to_string(),
                agent_id: e.agent_id.to_string(),
                execution_id: e.execution_id.to_string(),
                kind_label: kind_label.to_string(),
                summary,
                details_json: serde_json::to_string(&e.kind).unwrap_or_default(),
                hash: e.hash.clone(),
                created_at: e.timestamp.timestamp_millis(),
            }
        })
        .collect())
}

/// Denetim hash zincirinin bütünlüğünü doğrula (bellekteki pencere üzerinde).
/// Sınırlar için bkz. `logging::audit::ChainStatus`.
pub fn verify_audit_chain() -> Result<AuditChainStatusResponse, String> {
    let rt = require_runtime()?;
    let s = rt.audit_log.verify_chain();
    Ok(AuditChainStatusResponse {
        ok: s.ok,
        verified: s.verified as u32,
        legacy: s.legacy as u32,
        broken_event_id: s.broken_at.map(|(_, id)| id.to_string()),
        broken_index: s.broken_at.map(|(i, _)| i as u32),
        head_hash: s.head_hash,
    })
}

/// Dışarıda saklanan bir çıpanın (eski zincir başı) zincirde olup olmadığını söyler.
/// `not_found` sonucunun iki olası nedeni için bkz. `logging::audit::AnchorCheck`.
pub fn verify_audit_anchor(anchor: String) -> Result<AuditAnchorResponse, String> {
    let rt = require_runtime()?;
    let r = match rt.audit_log.verify_anchor(&anchor) {
        AnchorCheck::InvalidFormat => AuditAnchorResponse {
            state: "invalid".to_string(),
            position: None,
            events_after: 0,
            chain_ok: false,
            window_events: 0,
            oldest_created_at: None,
        },
        AnchorCheck::Found {
            index,
            events_after,
            chain_ok,
        } => AuditAnchorResponse {
            state: "found".to_string(),
            position: Some(index as u32),
            events_after: events_after as u32,
            chain_ok,
            window_events: 0,
            oldest_created_at: None,
        },
        AnchorCheck::NotFound {
            window_events,
            oldest_ms,
        } => AuditAnchorResponse {
            state: "not_found".to_string(),
            position: None,
            events_after: 0,
            chain_ok: false,
            window_events: window_events as u32,
            oldest_created_at: oldest_ms,
        },
    };
    Ok(r)
}
