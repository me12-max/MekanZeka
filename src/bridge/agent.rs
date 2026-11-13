// ============================================================
// src/bridge/agent.rs
//
// FRB bridge için in-memory agent/workflow execution kaydı.
// REST tarafındaki AppState'te benzer yapı mevcut —
// mobile bridge'e özgü ayrı registry buraya taşındı.
// ============================================================

use chrono::{DateTime, Utc};
use dashmap::DashMap;
use serde::{Deserialize, Serialize};
use std::sync::Arc;
use tracing::warn;
use uuid::Uuid;

use crate::persistence::engine::{PersistenceEngine, RecordKind};

// ── Agent ────────────────────────────────────────────────────

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AgentEntry {
    pub execution_id: Uuid,
    pub agent_id: Uuid,
    pub objective: String,
    pub status: String, // "running" | "completed" | "failed" | "pending_approval"
    pub error: Option<String>,
    pub started_at: DateTime<Utc>,
    pub finished_at: Option<DateTime<Utc>>,
    /// V10 Sprint 5: status "pending_approval" olduğunda dolu —
    /// respond_to_approval()'a geçilecek kimlik.
    pub pending_approval_id: Option<Uuid>,
}

pub type AgentRegistry = Arc<DashMap<Uuid, AgentEntry>>;

// ── Kalıcılık ────────────────────────────────────────────────

/// Diskte tutulan en yeni çalıştırma sayısı (eskiler açılışta budanır).
pub const MAX_PERSISTED_EXECUTIONS: usize = 200;

/// Saklama anahtarı: başlangıç zamanı (µs, big-endian) ‖ execution_id.
/// Başlangıç zamanı değişmediği için bir çalıştırmanın anahtarı güncellemeler
/// boyunca SABİTTİR (aynı kaydın üzerine yazılır) ve sled sırası kronolojiktir.
fn entry_key(e: &AgentEntry) -> Vec<u8> {
    let micros = e.started_at.timestamp_micros().max(0) as u64;
    let mut key = Vec::with_capacity(24);
    key.extend_from_slice(&micros.to_be_bytes());
    key.extend_from_slice(e.execution_id.as_bytes());
    key
}

/// Bir çalıştırma kaydını diske yazar (varsa üzerine yazar). Hata, çalıştırmayı
/// durdurmaz: yalnızca loglanır (geçmiş en iyi çabayla saklanır).
pub fn persist_entry(engine: &PersistenceEngine, entry: &AgentEntry) {
    match serde_json::to_vec(entry) {
        Ok(bytes) => {
            // Onay kayıtlarıyla aynı dayanıklılık: yazıp hemen diske zorla (uygulama
            // aniden ölse bile başlangıç/bitiş kaybolmasın).
            let written = engine
                .put_record(RecordKind::Executions, &entry_key(entry), &bytes)
                .and_then(|_| engine.flush_records());
            if let Err(err) = written {
                warn!(error = ?err, execution_id = %entry.execution_id, "Çalıştırma kaydı yazılamadı");
            }
        }
        Err(err) => {
            warn!(error = ?err, execution_id = %entry.execution_id, "Çalıştırma kaydı serileştirilemedi");
        }
    }
}

/// Diskteki tüm çalıştırma kayıtları, en eskiden en yeniye. Okunamayan tek bir
/// kayıt tüm geçmişi mahvetmesin diye atlanır ve loglanır.
pub fn load_entries(engine: &PersistenceEngine) -> Vec<AgentEntry> {
    let records = match engine.load_records(RecordKind::Executions) {
        Ok(r) => r,
        Err(err) => {
            warn!(error = ?err, "Çalıştırma geçmişi okunamadı");
            return Vec::new();
        }
    };
    records
        .into_iter()
        .filter_map(
            |(_, value)| match serde_json::from_slice::<AgentEntry>(&value) {
                Ok(e) => Some(e),
                Err(err) => {
                    warn!(error = ?err, "Bozuk çalıştırma kaydı atlandı");
                    None
                }
            },
        )
        .collect()
}

/// En yeni `keep` kaydı bırakıp eskileri siler; silinen sayısını döndürür.
pub fn prune_entries(engine: &PersistenceEngine, keep: usize) -> usize {
    let Ok(records) = engine.load_records(RecordKind::Executions) else {
        return 0;
    };
    if records.len() <= keep {
        return 0;
    }
    let extra = records.len() - keep;
    let mut removed = 0;
    for (key, _) in records.iter().take(extra) {
        if engine.delete_record(RecordKind::Executions, key).is_ok() {
            removed += 1;
        }
    }
    removed
}

/// Uygulama kapanırken "running" kalmış bir çalıştırma artık çalışmıyor:
/// dürüstçe "failed / kesintiye uğradı" olarak işaretler. Değiştiyse `true`.
pub fn mark_interrupted(entry: &mut AgentEntry, now: DateTime<Utc>) -> bool {
    if entry.status != "running" {
        return false;
    }
    entry.status = "failed".into();
    entry.error = Some(
        "Uygulama kapandığı için çalıştırma yarıda kesildi. Kesilmeden önce bazı \
         adımlar uygulanmış olabilir; ayrıntı için Denetim kayıtlarına bak."
            .to_string(),
    );
    entry.finished_at = Some(now);
    entry.pending_approval_id = None;
    true
}

// ── Workflow ─────────────────────────────────────────────────

// Tanım `workflows::agent_tool`'da (agent aracı da aynı kaydı kullanır; `workflows`,
// `bridge`'i import edemez — architecture_tests).
pub use crate::workflows::agent_tool::{WorkflowEntry, WorkflowRegistry};

#[cfg(test)]
mod tests {
    use super::*;

    fn engine(dir: &std::path::Path) -> Arc<PersistenceEngine> {
        Arc::new(PersistenceEngine::open(dir.to_str().unwrap()).expect("db açılmalı"))
    }

    fn entry(secs_ago: i64, status: &str) -> AgentEntry {
        AgentEntry {
            execution_id: Uuid::new_v4(),
            agent_id: Uuid::new_v4(),
            objective: format!("hedef {secs_ago}"),
            status: status.to_string(),
            error: None,
            started_at: Utc::now() - chrono::Duration::seconds(secs_ago),
            finished_at: None,
            pending_approval_id: None,
        }
    }

    #[test]
    fn entries_survive_reopen_oldest_first() {
        let dir = tempfile::tempdir().unwrap();
        let (old, new) = (entry(100, "completed"), entry(10, "failed"));
        {
            let e = engine(dir.path());
            // Ters sırada yaz: sıralama anahtardan (başlangıç zamanı) gelmeli.
            persist_entry(&e, &new);
            persist_entry(&e, &old);
        }
        let loaded = load_entries(&engine(dir.path()));
        assert_eq!(loaded.len(), 2);
        assert_eq!(loaded[0].execution_id, old.execution_id);
        assert_eq!(loaded[1].execution_id, new.execution_id);
        assert_eq!(loaded[1].status, "failed");
        assert_eq!(loaded[0].objective, "hedef 100");
    }

    #[test]
    fn updating_an_entry_overwrites_instead_of_duplicating() {
        let dir = tempfile::tempdir().unwrap();
        let e = engine(dir.path());
        let mut en = entry(5, "running");
        persist_entry(&e, &en);
        en.status = "completed".into();
        en.finished_at = Some(Utc::now());
        persist_entry(&e, &en);

        let loaded = load_entries(&e);
        assert_eq!(loaded.len(), 1, "aynı anahtar: tek kayıt");
        assert_eq!(loaded[0].status, "completed");
    }

    #[test]
    fn prune_keeps_the_newest_entries() {
        let dir = tempfile::tempdir().unwrap();
        let e = engine(dir.path());
        for i in 0..5 {
            persist_entry(&e, &entry(1000 - i * 10, "completed"));
        }
        assert_eq!(prune_entries(&e, 3), 2);
        let loaded = load_entries(&e);
        assert_eq!(loaded.len(), 3);
        // En yeni üçü kaldı: hedef 980, 970, 960 (960 en yenisi).
        assert_eq!(loaded.last().unwrap().objective, "hedef 960");
        assert_eq!(prune_entries(&e, 3), 0, "ikinci budama bir şey silmez");
    }

    #[test]
    fn only_running_entries_are_marked_interrupted() {
        let now = Utc::now();
        let mut running = entry(1, "running");
        assert!(mark_interrupted(&mut running, now));
        assert_eq!(running.status, "failed");
        assert!(running.error.as_deref().unwrap().contains("yarıda kesildi"));
        assert_eq!(running.finished_at, Some(now));

        for status in ["completed", "failed", "denied", "pending_approval"] {
            let mut e = entry(1, status);
            assert!(!mark_interrupted(&mut e, now), "{status} değişmemeli");
            assert_eq!(e.status, status);
        }
    }

    #[test]
    fn a_corrupt_record_is_skipped_not_fatal() {
        let dir = tempfile::tempdir().unwrap();
        let e = engine(dir.path());
        let good = entry(5, "completed");
        persist_entry(&e, &good);
        e.put_record(RecordKind::Executions, b"bozuk-anahtar", b"{not json")
            .unwrap();
        let loaded = load_entries(&e);
        assert_eq!(loaded.len(), 1);
        assert_eq!(loaded[0].execution_id, good.execution_id);
    }
}
