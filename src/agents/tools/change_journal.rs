//! Agent değişiklik günlüğü: workspace araçlarının yaptığı dosya
//! değişikliklerinin ÖNCE/SONRA içeriğini sınırlı bellekte tutar.
//!
//! Neden: arayüzün "Dosyalar" sekmesi git deposu olmayan çalışma alanında diff
//! gösteremiyordu ve agent'ın yaptığı bir değişikliği geri almanın yolu yoktu.
//! Günlük git'ten bağımsızdır.
//!
//! Sınırlar (bellek koruması): kayıt başına içerik ≤ [`MAX_CONTENT_BYTES`]
//! (aşılırsa içerik tutulmaz, kayıt `clipped` olur ve geri alınamaz), en çok
//! [`MAX_RECORDS`] kayıt, toplam ≤ [`MAX_TOTAL_BYTES`] (en eski kayıtlar düşer).
//! Günlük yalnızca bellekte yaşar; uygulama kapanınca silinir.
//!
//! Güvenlik: günlük kayıt tutar, yetki VERMEZ. Geri alma (bkz.
//! `bridge::api::agent_changes`) yalnızca dosya hâlâ agent'ın bıraktığı
//! içerikteyse çalışır; kullanıcının sonraki düzenlemesini ezmez.

use std::collections::VecDeque;
use std::sync::{Mutex, MutexGuard, OnceLock};
use std::time::{SystemTime, UNIX_EPOCH};

pub const MAX_RECORDS: usize = 200;
pub const MAX_CONTENT_BYTES: usize = 256 * 1024;
pub const MAX_TOTAL_BYTES: usize = 8 * 1024 * 1024;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ChangeKind {
    Created,
    Modified,
    Deleted,
    /// `path` = yeni yol; eski yol burada.
    Renamed {
        from: String,
    },
}

impl ChangeKind {
    pub fn label(&self) -> &'static str {
        match self {
            ChangeKind::Created => "created",
            ChangeKind::Modified => "modified",
            ChangeKind::Deleted => "deleted",
            ChangeKind::Renamed { .. } => "renamed",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChangeRecord {
    pub seq: u64,
    pub ts_ms: u64,
    pub tool: String,
    pub path: String,
    pub kind: ChangeKind,
    /// Değişiklikten önceki metin (yoksa/okunamadıysa/çok büyükse `None`).
    pub before: Option<String>,
    /// Değişiklikten sonraki metin.
    pub after: Option<String>,
    /// İçerik boyut/ikili nedeniyle tutulamadı → diff yok, geri alma yok.
    pub clipped: bool,
    pub reverted: bool,
}

impl ChangeRecord {
    fn bytes(&self) -> usize {
        self.before.as_ref().map_or(0, String::len) + self.after.as_ref().map_or(0, String::len)
    }

    /// Geri alma için gereken içerik elde mi?
    pub fn is_revertible(&self) -> bool {
        if self.reverted {
            return false;
        }
        match &self.kind {
            ChangeKind::Created => self.after.is_some() && !self.clipped,
            ChangeKind::Modified => self.before.is_some() && self.after.is_some() && !self.clipped,
            ChangeKind::Deleted => self.before.is_some() && !self.clipped,
            ChangeKind::Renamed { .. } => true,
        }
    }
}

/// Yazılacak içeriği sınırlar: çok büyükse `(None, true)`.
pub fn bound_content(text: Option<String>) -> (Option<String>, bool) {
    match text {
        Some(t) if t.len() > MAX_CONTENT_BYTES => (None, true),
        other => (other, false),
    }
}

#[derive(Debug, Default)]
pub struct ChangeJournal {
    records: VecDeque<ChangeRecord>,
    next_seq: u64,
    total_bytes: usize,
}

impl ChangeJournal {
    pub fn new() -> Self {
        Self::default()
    }

    /// Kaydı ekler; `seq` atanır ve döndürülür. Sınırlar aşılırsa en eskiler düşer.
    #[allow(clippy::too_many_arguments)]
    pub fn record(
        &mut self,
        tool: &str,
        path: &str,
        kind: ChangeKind,
        before: Option<String>,
        after: Option<String>,
        mut clipped: bool,
        ts_ms: u64,
    ) -> u64 {
        let (before, c1) = bound_content(before);
        let (after, c2) = bound_content(after);
        clipped |= c1 || c2;
        self.next_seq += 1;
        let rec = ChangeRecord {
            seq: self.next_seq,
            ts_ms,
            tool: tool.to_string(),
            path: path.replace('\\', "/"),
            kind,
            before,
            after,
            clipped,
            reverted: false,
        };
        self.total_bytes += rec.bytes();
        self.records.push_back(rec);
        while self.records.len() > MAX_RECORDS
            || (self.total_bytes > MAX_TOTAL_BYTES && self.records.len() > 1)
        {
            if let Some(old) = self.records.pop_front() {
                self.total_bytes = self.total_bytes.saturating_sub(old.bytes());
            }
        }
        self.next_seq
    }

    pub fn get(&self, seq: u64) -> Option<&ChangeRecord> {
        self.records.iter().find(|r| r.seq == seq)
    }

    /// Yeniden eskiye doğru, isteğe bağlı yol süzgeciyle en çok `limit` kayıt.
    pub fn list(&self, path: Option<&str>, limit: usize) -> Vec<ChangeRecord> {
        let wanted = path.map(|p| p.replace('\\', "/"));
        self.records
            .iter()
            .rev()
            .filter(|r| match &wanted {
                Some(p) => &r.path == p,
                None => true,
            })
            .take(limit)
            .cloned()
            .collect()
    }

    pub fn mark_reverted(&mut self, seq: u64) -> bool {
        match self.records.iter_mut().find(|r| r.seq == seq) {
            Some(r) => {
                r.reverted = true;
                true
            }
            None => false,
        }
    }

    pub fn len(&self) -> usize {
        self.records.len()
    }

    pub fn is_empty(&self) -> bool {
        self.records.is_empty()
    }

    pub fn total_bytes(&self) -> usize {
        self.total_bytes
    }
}

/// Geri alma kararı için dosyanın ŞİMDİKİ durumu.
#[derive(Debug, Clone, Default)]
pub struct RevertProbe {
    /// `record.path` şu an var mı?
    pub exists: bool,
    /// Varsa ve okunabiliyorsa şimdiki metni.
    pub text: Option<String>,
    /// `Renamed` için eski yol şu an var mı?
    pub from_exists: bool,
}

/// Geri almak için yapılacak tek işlem.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RevertAction {
    Write { path: String, content: String },
    Delete { path: String },
    Rename { from: String, to: String },
}

/// Kaydı GÜVENLE geri alabilir miyiz? Dosya agent'ın bıraktığından farklıysa
/// (kullanıcı sonradan düzenlemişse) reddeder: kullanıcının işini ezmez.
pub fn plan_revert(rec: &ChangeRecord, probe: &RevertProbe) -> Result<RevertAction, String> {
    if rec.reverted {
        return Err("Bu değişiklik zaten geri alınmış.".into());
    }
    if !rec.is_revertible() {
        return Err("Bu değişiklik geri alınamaz (içerik saklanamadı ya da dizin).".into());
    }
    let changed = "Dosya agent'tan sonra değişmiş; kullanıcı işini ezmemek için geri alınmadı.";
    match &rec.kind {
        ChangeKind::Created => {
            if !probe.exists {
                return Err("Dosya zaten yok.".into());
            }
            if probe.text != rec.after {
                return Err(changed.into());
            }
            Ok(RevertAction::Delete {
                path: rec.path.clone(),
            })
        }
        ChangeKind::Modified => {
            if !probe.exists {
                return Err("Dosya artık yok; geri alınamaz.".into());
            }
            if probe.text != rec.after {
                return Err(changed.into());
            }
            Ok(RevertAction::Write {
                path: rec.path.clone(),
                content: rec.before.clone().unwrap_or_default(),
            })
        }
        ChangeKind::Deleted => {
            if probe.exists {
                return Err("Aynı yolda yeni bir dosya var; geri alınmadı.".into());
            }
            Ok(RevertAction::Write {
                path: rec.path.clone(),
                content: rec.before.clone().unwrap_or_default(),
            })
        }
        ChangeKind::Renamed { from } => {
            if !probe.exists {
                return Err("Yeniden adlandırılan dosya artık yok.".into());
            }
            if probe.from_exists {
                return Err("Eski yolda başka bir dosya var; geri alınmadı.".into());
            }
            Ok(RevertAction::Rename {
                from: rec.path.clone(),
                to: from.clone(),
            })
        }
    }
}

/// Süreç başına tek günlük (workspace de süreç başına tektir).
pub fn global() -> MutexGuard<'static, ChangeJournal> {
    static JOURNAL: OnceLock<Mutex<ChangeJournal>> = OnceLock::new();
    JOURNAL
        .get_or_init(|| Mutex::new(ChangeJournal::new()))
        .lock()
        .unwrap_or_else(|e| e.into_inner())
}

pub fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn rec(j: &mut ChangeJournal, path: &str, before: Option<&str>, after: Option<&str>) -> u64 {
        j.record(
            "workspace_write",
            path,
            ChangeKind::Modified,
            before.map(str::to_string),
            after.map(str::to_string),
            false,
            1,
        )
    }

    #[test]
    fn seq_increases_and_get_finds_records() {
        let mut j = ChangeJournal::new();
        let a = rec(&mut j, "a.txt", Some("1"), Some("2"));
        let b = rec(&mut j, "b.txt", None, Some("x"));
        assert_eq!((a, b), (1, 2));
        assert_eq!(j.get(a).unwrap().path, "a.txt");
        assert!(j.get(99).is_none());
    }

    #[test]
    fn list_is_newest_first_and_filters_by_normalized_path() {
        let mut j = ChangeJournal::new();
        rec(&mut j, "a.txt", Some("1"), Some("2"));
        rec(&mut j, "dir\\b.txt", Some("1"), Some("2"));
        rec(&mut j, "a.txt", Some("2"), Some("3"));
        let all = j.list(None, 10);
        assert_eq!(all.iter().map(|r| r.seq).collect::<Vec<_>>(), vec![3, 2, 1]);
        let only_a = j.list(Some("a.txt"), 10);
        assert_eq!(only_a.iter().map(|r| r.seq).collect::<Vec<_>>(), vec![3, 1]);
        assert_eq!(j.list(Some("dir/b.txt"), 10).len(), 1);
        assert_eq!(j.list(None, 1).len(), 1);
    }

    #[test]
    fn oversized_content_is_dropped_and_marks_clipped() {
        let mut j = ChangeJournal::new();
        let big = "x".repeat(MAX_CONTENT_BYTES + 1);
        let seq = j.record(
            "workspace_write",
            "big.txt",
            ChangeKind::Modified,
            Some("small".into()),
            Some(big),
            false,
            1,
        );
        let r = j.get(seq).unwrap();
        assert!(r.clipped);
        assert!(r.after.is_none());
        assert!(!r.is_revertible());
    }

    #[test]
    fn record_count_is_bounded_oldest_first() {
        let mut j = ChangeJournal::new();
        for i in 0..(MAX_RECORDS + 25) {
            rec(&mut j, &format!("f{i}.txt"), Some("a"), Some("b"));
        }
        assert_eq!(j.len(), MAX_RECORDS);
        assert!(j.get(1).is_none(), "en eski düşmeli");
        assert!(j.get((MAX_RECORDS + 25) as u64).is_some());
    }

    #[test]
    fn total_bytes_budget_evicts_old_records_but_keeps_the_newest() {
        let mut j = ChangeJournal::new();
        let chunk = "y".repeat(MAX_CONTENT_BYTES); // kayıt başına ≈ 512 KiB
        for i in 0..40 {
            j.record(
                "workspace_write",
                &format!("f{i}.txt"),
                ChangeKind::Modified,
                Some(chunk.clone()),
                Some(chunk.clone()),
                false,
                1,
            );
        }
        assert!(j.total_bytes() <= MAX_TOTAL_BYTES);
        assert!(j.get(40).is_some(), "en yeni kayıt korunur");
        assert!(j.len() < 40);
    }

    #[test]
    fn revertibility_rules() {
        let mut j = ChangeJournal::new();
        let m = rec(&mut j, "a", Some("1"), Some("2"));
        assert!(j.get(m).unwrap().is_revertible());
        let c = j.record(
            "t",
            "n",
            ChangeKind::Created,
            None,
            Some("".into()),
            false,
            1,
        );
        assert!(j.get(c).unwrap().is_revertible());
        let d = j.record(
            "t",
            "d",
            ChangeKind::Deleted,
            Some("x".into()),
            None,
            false,
            1,
        );
        assert!(j.get(d).unwrap().is_revertible());
        let dir = j.record("t", "dir", ChangeKind::Deleted, None, None, false, 1);
        assert!(
            !j.get(dir).unwrap().is_revertible(),
            "silinen dizin geri alınamaz"
        );
        let r = j.record(
            "t",
            "new",
            ChangeKind::Renamed { from: "old".into() },
            None,
            None,
            false,
            1,
        );
        assert!(j.get(r).unwrap().is_revertible());

        assert!(j.mark_reverted(m));
        assert!(
            !j.get(m).unwrap().is_revertible(),
            "ikinci kez geri alınmaz"
        );
        assert!(!j.mark_reverted(999));
    }

    fn probe(exists: bool, text: Option<&str>, from_exists: bool) -> RevertProbe {
        RevertProbe {
            exists,
            text: text.map(str::to_string),
            from_exists,
        }
    }

    fn get(j: &ChangeJournal, seq: u64) -> ChangeRecord {
        j.get(seq).unwrap().clone()
    }

    #[test]
    fn revert_modified_only_when_file_is_still_what_the_agent_left() {
        let mut j = ChangeJournal::new();
        let s = rec(&mut j, "a.txt", Some("eski"), Some("yeni"));
        let r = get(&j, s);
        assert_eq!(
            plan_revert(&r, &probe(true, Some("yeni"), false)),
            Ok(RevertAction::Write {
                path: "a.txt".into(),
                content: "eski".into()
            })
        );
        // Kullanıcı sonradan düzenlemiş → reddedilir.
        let e = plan_revert(&r, &probe(true, Some("kullanici"), false)).unwrap_err();
        assert!(e.contains("değişmiş"), "{e}");
        assert!(plan_revert(&r, &probe(false, None, false)).is_err());
    }

    #[test]
    fn revert_created_deletes_only_an_untouched_file() {
        let mut j = ChangeJournal::new();
        let s = j.record(
            "t",
            "n.txt",
            ChangeKind::Created,
            None,
            Some("x".into()),
            false,
            1,
        );
        let r = get(&j, s);
        assert_eq!(
            plan_revert(&r, &probe(true, Some("x"), false)),
            Ok(RevertAction::Delete {
                path: "n.txt".into()
            })
        );
        assert!(plan_revert(&r, &probe(true, Some("y"), false)).is_err());
        assert!(plan_revert(&r, &probe(false, None, false)).is_err());
    }

    #[test]
    fn revert_deleted_restores_unless_the_path_was_reused() {
        let mut j = ChangeJournal::new();
        let s = j.record(
            "t",
            "d.txt",
            ChangeKind::Deleted,
            Some("icerik".into()),
            None,
            false,
            1,
        );
        let r = get(&j, s);
        assert_eq!(
            plan_revert(&r, &probe(false, None, false)),
            Ok(RevertAction::Write {
                path: "d.txt".into(),
                content: "icerik".into()
            })
        );
        assert!(plan_revert(&r, &probe(true, Some("baska"), false)).is_err());
    }

    #[test]
    fn revert_rename_moves_back_unless_old_path_is_taken() {
        let mut j = ChangeJournal::new();
        let s = j.record(
            "t",
            "yeni.txt",
            ChangeKind::Renamed {
                from: "eski.txt".into(),
            },
            None,
            None,
            false,
            1,
        );
        let r = get(&j, s);
        assert_eq!(
            plan_revert(&r, &probe(true, None, false)),
            Ok(RevertAction::Rename {
                from: "yeni.txt".into(),
                to: "eski.txt".into()
            })
        );
        assert!(plan_revert(&r, &probe(true, None, true)).is_err());
        assert!(plan_revert(&r, &probe(false, None, false)).is_err());
    }

    #[test]
    fn revert_refuses_reverted_and_unrevertible_records() {
        let mut j = ChangeJournal::new();
        let s = rec(&mut j, "a", Some("1"), Some("2"));
        j.mark_reverted(s);
        assert!(plan_revert(&get(&j, s), &probe(true, Some("2"), false)).is_err());
        let d = j.record("t", "dir", ChangeKind::Deleted, None, None, true, 1);
        assert!(plan_revert(&get(&j, d), &probe(false, None, false)).is_err());
    }
}
