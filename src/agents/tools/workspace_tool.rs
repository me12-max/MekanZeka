//! Workspace agent tools — mekanzeka-workspace v0.5+ köprüsü.
//!
//! Her instance tek bir `WorkspaceToolKind` taşır; capability / risk / approval
//! kararı SecurityGovernor hattındadır. Workspace yalnız güvenli primitive uygular.

use std::sync::Arc;

use async_trait::async_trait;
use mekanzeka_workspace::{Workspace, WorkspaceToolRequest, WorkspaceToolResponse};

use crate::agents::capabilities::AgentCapability;
use crate::agents::tools::change_journal::{self, ChangeKind};
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};

/// Agent okumalarının varsayılan / azami bayt sınırı.
const DEFAULT_READ_BYTES: usize = 32 * 1024;
const MAX_READ_BYTES: usize = 128 * 1024;
/// Genel araç çıktısı tavanı. Planlayıcı geçmişindeki son-adım bütçesiyle
/// (`planner::HISTORY_LAST_OUTPUT_CHARS`) aynı tutulur: agent'ın GÖRDÜĞÜ ile
/// aracın ürettiği ayrışmasın, kırpma da sessiz değil açıklamalı olsun.
const MAX_OUTPUT_CHARS: usize = 12_000;

// ── workspace_read penceresi (Faz 2c) ─────────────────────────
/// Diskten okunabilecek en büyük dosya (bellek koruması). Bundan büyük dosya hata.
const HARD_FILE_BYTES: usize = 1024 * 1024;
/// Tek çağrıda dönen içerik penceresi (karakter): varsayılan / azami.
const DEFAULT_WINDOW_CHARS: usize = 8_000;
const MAX_WINDOW_CHARS: usize = 10_000;

/// `workspace_read` penceresinin konumu (1 tabanlı satırlar).
#[derive(Debug, PartialEq, Eq)]
struct ReadWindow {
    start_line: usize,
    /// Pencerede son yer alan satır (içerik boşsa `start_line - 1`).
    end_line: usize,
    total_lines: usize,
    /// Dosyanın tamamı görünmüyor (sonda satır kaldı ya da bir satır kırpıldı).
    truncated: bool,
    /// Tek bir satır pencereden uzundu ve kırpıldı (devamı okunamaz).
    line_clipped: bool,
}

impl ReadWindow {
    fn next_start_line(&self) -> Option<usize> {
        (self.end_line < self.total_lines).then_some(self.end_line + 1)
    }
}

/// `content`'in `start_line`'dan başlayan, en çok `max_chars` karakterlik
/// satır penceresini döndürür. En az bir satır (gerekirse kırpılmış) verilir;
/// böylece `next_start_line` ile ilerleyen agent asla aynı yerde takılmaz.
fn window_lines(
    content: &str,
    start_line: usize,
    max_chars: usize,
) -> Result<(String, ReadWindow), String> {
    let lines: Vec<&str> = content.split_inclusive('\n').collect();
    let total = lines.len();
    let start = start_line.max(1);
    if total == 0 {
        return Ok((
            String::new(),
            ReadWindow {
                start_line: 1,
                end_line: 0,
                total_lines: 0,
                truncated: false,
                line_clipped: false,
            },
        ));
    }
    if start > total {
        return Err(format!(
            "workspace_read: başlangıç satırı {start}, dosya yalnızca {total} satır"
        ));
    }
    let mut out = String::new();
    let mut used = 0usize;
    let mut end = start - 1;
    let mut line_clipped = false;
    for line in &lines[start - 1..] {
        let len = line.chars().count();
        if used + len > max_chars {
            if end == start - 1 {
                out.extend(line.chars().take(max_chars));
                end = start;
                line_clipped = true;
            }
            break;
        }
        out.push_str(line);
        used += len;
        end += 1;
    }
    let truncated = line_clipped || end < total;
    Ok((
        out,
        ReadWindow {
            start_line: start,
            end_line: end,
            total_lines: total,
            truncated,
            line_clipped,
        },
    ))
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum WorkspaceToolKind {
    // ── read-only ──────────────────────────────────────────
    Read,
    List,
    Search,
    FileMetadata,
    ListMetadata,
    FindSymbols,
    FileSymbols,
    GitStatus,
    GitDiff,
    GitBlame,
    GitLog,
    GitWorktreeList,
    GetDiagnostics,
    // ── write ──────────────────────────────────────────────
    CreateFile,
    CreateDirectory,
    Write,
    Patch,
    ApplyTextEdits,
    GitStage,
    GitUnstage,
    GitCommit,
    // ── mutate (yüksek risk) ───────────────────────────────
    Rename,
    Delete,
}

impl WorkspaceToolKind {
    /// Tüm araçlar (önce salt-okunur).
    pub const ALL: [WorkspaceToolKind; 23] = [
        WorkspaceToolKind::Read,
        WorkspaceToolKind::List,
        WorkspaceToolKind::Search,
        WorkspaceToolKind::FileMetadata,
        WorkspaceToolKind::ListMetadata,
        WorkspaceToolKind::FindSymbols,
        WorkspaceToolKind::FileSymbols,
        WorkspaceToolKind::GitStatus,
        WorkspaceToolKind::GitDiff,
        WorkspaceToolKind::GitBlame,
        WorkspaceToolKind::GitLog,
        WorkspaceToolKind::GitWorktreeList,
        WorkspaceToolKind::GetDiagnostics,
        WorkspaceToolKind::CreateFile,
        WorkspaceToolKind::CreateDirectory,
        WorkspaceToolKind::Write,
        WorkspaceToolKind::Patch,
        WorkspaceToolKind::ApplyTextEdits,
        WorkspaceToolKind::GitStage,
        WorkspaceToolKind::GitUnstage,
        WorkspaceToolKind::GitCommit,
        WorkspaceToolKind::Rename,
        WorkspaceToolKind::Delete,
    ];

    pub fn is_read_only(self) -> bool {
        matches!(
            self,
            Self::Read
                | Self::List
                | Self::Search
                | Self::FileMetadata
                | Self::ListMetadata
                | Self::FindSymbols
                | Self::FileSymbols
                | Self::GitStatus
                | Self::GitDiff
                | Self::GitBlame
                | Self::GitLog
                | Self::GitWorktreeList
                | Self::GetDiagnostics
        )
    }

    pub fn is_mutating(self) -> bool {
        matches!(self, Self::Rename | Self::Delete)
    }

    pub fn is_write(self) -> bool {
        matches!(
            self,
            Self::CreateFile
                | Self::CreateDirectory
                | Self::Write
                | Self::Patch
                | Self::ApplyTextEdits
                | Self::GitStage
                | Self::GitUnstage
                | Self::GitCommit
        )
    }

    pub fn required_capability(self) -> AgentCapability {
        if self.is_mutating() {
            AgentCapability::WorkspaceMutate
        } else if self.is_write() {
            AgentCapability::WorkspaceWrite
        } else {
            AgentCapability::WorkspaceRead
        }
    }

    pub fn tool_name(self) -> &'static str {
        match self {
            Self::Read => "workspace_read",
            Self::List => "workspace_list",
            Self::Search => "workspace_search",
            Self::FileMetadata => "workspace_file_metadata",
            Self::ListMetadata => "workspace_list_metadata",
            Self::FindSymbols => "workspace_find_symbols",
            Self::FileSymbols => "workspace_file_symbols",
            Self::GitStatus => "workspace_git_status",
            Self::GitDiff => "workspace_git_diff",
            Self::GitBlame => "workspace_git_blame",
            Self::GitLog => "workspace_git_log",
            Self::GitWorktreeList => "workspace_git_worktree_list",
            Self::GetDiagnostics => "workspace_get_diagnostics",
            Self::CreateFile => "workspace_create_file",
            Self::CreateDirectory => "workspace_create_directory",
            Self::Write => "workspace_write",
            Self::Patch => "workspace_patch",
            Self::ApplyTextEdits => "workspace_apply_text_edits",
            Self::GitStage => "workspace_git_stage",
            Self::GitUnstage => "workspace_git_unstage",
            Self::GitCommit => "workspace_git_commit",
            Self::Rename => "workspace_rename",
            Self::Delete => "workspace_delete",
        }
    }

    /// Yol taşıyan argüman indeksleri (erken path inspect için).
    fn path_arg_indexes(self) -> &'static [usize] {
        match self {
            Self::Search
            | Self::GitStatus
            | Self::GitWorktreeList
            | Self::ListMetadata
            | Self::FindSymbols
            | Self::GitCommit => &[],
            Self::GitDiff | Self::GitLog | Self::GetDiagnostics => &[], // path optional at 1 or 0
            Self::Rename => &[0, 1],
            Self::GitBlame => &[0],
            _ => &[0],
        }
    }
}

pub struct WorkspaceAgentTool {
    workspace: Arc<Workspace>,
    kind: WorkspaceToolKind,
}

impl WorkspaceAgentTool {
    pub fn new(workspace: Arc<Workspace>, kind: WorkspaceToolKind) -> Self {
        Self { workspace, kind }
    }

    /// Tüm kind'lar için tool seti üret.
    pub fn all_tools(workspace: Arc<Workspace>) -> Vec<Self> {
        WorkspaceToolKind::ALL
            .iter()
            .map(|k| Self::new(workspace.clone(), *k))
            .collect()
    }

    fn arg(&self, args: &[String], index: usize, name: &str) -> Result<String, String> {
        args.get(index)
            .cloned()
            .ok_or_else(|| format!("{}: eksik argüman `{name}`", self.kind.tool_name()))
    }

    fn opt_arg(&self, args: &[String], index: usize) -> Option<String> {
        args.get(index).cloned().filter(|s| !s.is_empty())
    }

    /// `workspace_read`: dosyayı (≤ [`HARD_FILE_BYTES`]) okur, istenen satırdan
    /// başlayan bir PENCERE döndürür. Büyük dosya artık hata değil; `window`
    /// alanı nerede kaldığını ve devam satırını söyler.
    fn invoke_read(&self, args: &[String]) -> Result<String, String> {
        let path = self.arg(args, 0, "path")?;
        let window_chars = args
            .get(1)
            .and_then(|v| v.trim().parse::<usize>().ok())
            .unwrap_or(DEFAULT_WINDOW_CHARS)
            .clamp(1, MAX_WINDOW_CHARS);
        let start_line = args
            .get(2)
            .and_then(|v| v.trim().parse::<usize>().ok())
            .unwrap_or(1);

        let response = self
            .workspace
            .execute_tool(WorkspaceToolRequest::ReadFile {
                path,
                max_bytes: Some(HARD_FILE_BYTES),
            })
            .map_err(|e| e.to_string())?;
        let WorkspaceToolResponse::File(doc) = response else {
            return Err("workspace_read: beklenmeyen yanıt".into());
        };
        let (content, win) = window_lines(&doc.content, start_line, window_chars)?;

        let mut value = serde_json::to_value(WorkspaceToolResponse::File(doc))
            .map_err(|e| format!("workspace response encode failed: {e}"))?;
        if let Some(obj) = value.as_object_mut() {
            obj.insert("content".into(), serde_json::Value::String(content));
            obj.insert(
                "window".into(),
                serde_json::json!({
                    "start_line": win.start_line,
                    "end_line": win.end_line,
                    "total_lines": win.total_lines,
                    "truncated": win.truncated,
                    "line_clipped": win.line_clipped,
                    "next_start_line": win.next_start_line(),
                }),
            );
        }
        Ok(value.to_string())
    }

    // ── Değişiklik günlüğü (Faz 3e) ──────────────────────────

    /// Dosyanın metnini günlük sınırı içinde okur (yok/ikili/büyükse `None`).
    fn journal_read(&self, path: &str) -> Option<String> {
        match self.workspace.execute_tool(WorkspaceToolRequest::ReadFile {
            path: path.to_string(),
            max_bytes: Some(change_journal::MAX_CONTENT_BYTES),
        }) {
            Ok(WorkspaceToolResponse::File(doc)) => Some(doc.content),
            _ => None,
        }
    }

    fn journal_exists(&self, path: &str) -> bool {
        matches!(self.workspace.file_metadata(path), Ok(Some(_)))
    }

    /// Mutasyondan ÖNCE durumu yakalar (yalnızca günlüğe alınan araçlar).
    fn journal_before(&self, args: &[String]) -> Option<JournalPre> {
        use WorkspaceToolKind as K;
        match self.kind {
            K::Write | K::Patch | K::CreateFile | K::Delete => {
                let path = args.first()?.clone();
                Some(JournalPre {
                    existed: self.journal_exists(&path),
                    before: self.journal_read(&path),
                    from: None,
                    path,
                })
            }
            K::Rename => Some(JournalPre {
                path: args.get(1)?.clone(),
                from: Some(args.first()?.clone()),
                existed: false,
                before: None,
            }),
            _ => None,
        }
    }

    /// Başarılı mutasyondan SONRA kaydı günlüğe yazar. Hata günlüğü bozmaz.
    fn journal_after(&self, pre: JournalPre) {
        use WorkspaceToolKind as K;
        let tool = self.kind.tool_name();
        let (kind, before, after, clipped) = match self.kind {
            K::Write | K::Patch => {
                let after = self.journal_read(&pre.path);
                let kind = if pre.existed {
                    ChangeKind::Modified
                } else {
                    ChangeKind::Created
                };
                let clipped = (pre.existed && pre.before.is_none()) || after.is_none();
                (kind, pre.before, after, clipped)
            }
            K::CreateFile => (ChangeKind::Created, None, Some(String::new()), false),
            K::Delete => {
                let clipped = pre.before.is_none();
                (ChangeKind::Deleted, pre.before, None, clipped)
            }
            K::Rename => (
                ChangeKind::Renamed {
                    from: pre.from.clone().unwrap_or_default(),
                },
                None,
                None,
                false,
            ),
            _ => return,
        };
        change_journal::global().record(
            tool,
            &pre.path,
            kind,
            before,
            after,
            clipped,
            change_journal::now_ms(),
        );
    }

    fn request(&self, args: &[String]) -> Result<WorkspaceToolRequest, String> {
        match self.kind {
            WorkspaceToolKind::Read => Ok(WorkspaceToolRequest::ReadFile {
                path: self.arg(args, 0, "path")?,
                max_bytes: Some(
                    args.get(1)
                        .and_then(|v| v.trim().parse::<usize>().ok())
                        .unwrap_or(DEFAULT_READ_BYTES)
                        .min(MAX_READ_BYTES),
                ),
            }),
            WorkspaceToolKind::List => Ok(WorkspaceToolRequest::ListFiles {
                path: self.arg(args, 0, "path")?,
                depth: args.get(1).and_then(|v| v.parse().ok()),
                include_hidden: args.get(2).and_then(|v| parse_bool(v)),
            }),
            WorkspaceToolKind::Search => Ok(WorkspaceToolRequest::Search {
                query: self.arg(args, 0, "query")?,
                case_sensitive: args.get(1).and_then(|v| parse_bool(v)),
                max_results: Some(
                    args.get(2)
                        .and_then(|v| v.trim().parse::<u32>().ok())
                        .unwrap_or(100)
                        .min(500),
                ),
                include_hidden: args.get(3).and_then(|v| parse_bool(v)),
                regex: args.get(4).and_then(|v| parse_bool(v)),
            }),
            WorkspaceToolKind::FileMetadata => Ok(WorkspaceToolRequest::FileMetadata {
                path: self.arg(args, 0, "path")?,
            }),
            WorkspaceToolKind::ListMetadata => Ok(WorkspaceToolRequest::ListMetadata),
            WorkspaceToolKind::FindSymbols => Ok(WorkspaceToolRequest::FindSymbols {
                name: self.arg(args, 0, "name")?,
                kind: None,
                path_prefix: self.opt_arg(args, 1),
                max_results: args.get(2).and_then(|v| v.parse().ok()),
            }),
            WorkspaceToolKind::FileSymbols => Ok(WorkspaceToolRequest::FileSymbols {
                path: self.arg(args, 0, "path")?,
            }),
            WorkspaceToolKind::GitStatus => Ok(WorkspaceToolRequest::GitStatus),
            WorkspaceToolKind::GitDiff => Ok(WorkspaceToolRequest::GitDiff {
                staged: args.first().and_then(|v| parse_bool(v)),
                path: self.opt_arg(args, 1),
            }),
            WorkspaceToolKind::GitBlame => Ok(WorkspaceToolRequest::GitBlame {
                path: self.arg(args, 0, "path")?,
                start_line: args.get(1).and_then(|v| v.parse().ok()),
                end_line: args.get(2).and_then(|v| v.parse().ok()),
            }),
            WorkspaceToolKind::GitLog => Ok(WorkspaceToolRequest::GitLog {
                max: args.first().and_then(|v| v.parse().ok()),
                path: self.opt_arg(args, 1),
            }),
            WorkspaceToolKind::GitWorktreeList => Ok(WorkspaceToolRequest::GitWorktreeList),
            WorkspaceToolKind::GetDiagnostics => Ok(WorkspaceToolRequest::GetDiagnostics {
                path: self.opt_arg(args, 0),
            }),
            WorkspaceToolKind::CreateFile => Ok(WorkspaceToolRequest::CreateFile {
                path: self.arg(args, 0, "path")?,
            }),
            WorkspaceToolKind::CreateDirectory => Ok(WorkspaceToolRequest::CreateDirectory {
                path: self.arg(args, 0, "path")?,
            }),
            WorkspaceToolKind::Write => Ok(WorkspaceToolRequest::WriteFile {
                path: self.arg(args, 0, "path")?,
                content: self.arg(args, 1, "content")?,
                expected_version: args.get(2).and_then(|v| v.parse().ok()),
            }),
            WorkspaceToolKind::Patch => {
                let edits = serde_json::from_str(&self.arg(args, 1, "edits_json")?)
                    .map_err(|e| format!("patch edits_json geçersiz: {e}"))?;
                Ok(WorkspaceToolRequest::ApplyPatch {
                    path: self.arg(args, 0, "path")?,
                    edits,
                    expected_version: args.get(2).and_then(|v| v.parse().ok()),
                })
            }
            WorkspaceToolKind::ApplyTextEdits => {
                let edits = serde_json::from_str(&self.arg(args, 1, "edits_json")?)
                    .map_err(|e| format!("text edits_json geçersiz: {e}"))?;
                Ok(WorkspaceToolRequest::ApplyTextEdits {
                    path: self.arg(args, 0, "path")?,
                    edits,
                    expected_version: args.get(2).and_then(|v| v.parse().ok()),
                })
            }
            WorkspaceToolKind::GitStage => Ok(WorkspaceToolRequest::GitStage {
                path: self.arg(args, 0, "path")?,
            }),
            WorkspaceToolKind::GitUnstage => Ok(WorkspaceToolRequest::GitUnstage {
                path: self.arg(args, 0, "path")?,
            }),
            WorkspaceToolKind::GitCommit => {
                let message = self.arg(args, 0, "message")?;
                if message.trim().is_empty() {
                    return Err("workspace_git_commit: commit mesajı boş olamaz".into());
                }
                Ok(WorkspaceToolRequest::GitCommit { message })
            }
            WorkspaceToolKind::Rename => Ok(WorkspaceToolRequest::Rename {
                from: self.arg(args, 0, "from")?,
                to: self.arg(args, 1, "to")?,
            }),
            WorkspaceToolKind::Delete => Ok(WorkspaceToolRequest::Delete {
                path: self.arg(args, 0, "path")?,
            }),
        }
    }
}

#[async_trait]
impl AgentTool for WorkspaceAgentTool {
    fn name(&self) -> &'static str {
        self.kind.tool_name()
    }

    fn description(&self) -> &'static str {
        match self.kind {
            WorkspaceToolKind::Read => {
                "Workspace'ten metin dosyası oku (satır penceresi). Argümanlar: [yol, (ops.) pencere_karakter \
                 (varsayılan 8000, azami 10000), (ops.) başlangıç_satırı (1 tabanlı)]. Dosya büyükse \
                 yanıttaki window.truncated=true olur; kaldığın yerden window.next_start_line ile devam et."
            }
            WorkspaceToolKind::List => {
                "Workspace dosya ağacını listele. Argümanlar: [yol, (ops.) derinlik, (ops.) gizlileri_dahil]."
            }
            WorkspaceToolKind::Search => {
                "Workspace içinde metin/regex ara. Argümanlar: [sorgu, (ops.) case_sensitive, (ops.) max, (ops.) hidden, (ops.) regex]."
            }
            WorkspaceToolKind::FileMetadata => {
                "Dosya metadata (hash, version, dil). Argümanlar: [yol]."
            }
            WorkspaceToolKind::ListMetadata => {
                "İndeksteki tüm dosya metadata listesi. Argümanlar: yok."
            }
            WorkspaceToolKind::FindSymbols => {
                "Sembol ara. Argümanlar: [name, (ops.) path_prefix, (ops.) max_results]."
            }
            WorkspaceToolKind::FileSymbols => "Dosyadaki semboller. Argümanlar: [yol].",
            WorkspaceToolKind::GitStatus => {
                "Git durumu (branch, porcelain entries). Argümanlar: yok."
            }
            WorkspaceToolKind::GitDiff => {
                "Git diff. Argümanlar: [(ops.) staged true/false, (ops.) path]."
            }
            WorkspaceToolKind::GitBlame => {
                "Git blame. Argümanlar: [path, (ops.) start_line, (ops.) end_line]."
            }
            WorkspaceToolKind::GitLog => "Git log. Argümanlar: [(ops.) max, (ops.) path].",
            WorkspaceToolKind::GitWorktreeList => "Git worktree listesi. Argümanlar: yok.",
            WorkspaceToolKind::GetDiagnostics => {
                "LSP diagnostics önbelleği. Argümanlar: [(ops.) path]."
            }
            WorkspaceToolKind::CreateFile => "Boş yeni dosya oluştur. Argümanlar: [yol].",
            WorkspaceToolKind::CreateDirectory => "Dizin oluştur. Argümanlar: [yol].",
            WorkspaceToolKind::Write => {
                "Dosya yaz. Argümanlar: [yol, content, (ops.) expected_version]."
            }
            WorkspaceToolKind::Patch => {
                "find/replace patch. Argümanlar: [yol, edits_json, (ops.) expected_version]."
            }
            WorkspaceToolKind::ApplyTextEdits => {
                "LSP text edit listesi uygula. Argümanlar: [yol, edits_json, (ops.) expected_version]."
            }
            WorkspaceToolKind::GitStage => {
                "Dosyayı git sahnesine al (tek yol, desen/'.' yok). Argümanlar: [yol]."
            }
            WorkspaceToolKind::GitUnstage => {
                "Dosyanın sahnelenmiş değişikliğini geri al. Argümanlar: [yol]."
            }
            WorkspaceToolKind::GitCommit => {
                "Sahnelenmiş değişikliklerle commit oluştur (her zaman insan onayı ister). Argümanlar: [mesaj]."
            }
            WorkspaceToolKind::Rename => "Yeniden adlandır. Argümanlar: [from, to].",
            WorkspaceToolKind::Delete => "Dosya/dizin sil. Argümanlar: [yol].",
        }
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(self.kind.required_capability())
    }

    fn risk_level(&self) -> RiskLevel {
        match self.kind {
            k if k.is_mutating() => RiskLevel::High,
            k if k.is_write() => RiskLevel::Medium,
            _ => RiskLevel::Low,
        }
    }

    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        let mut touches_git = false;
        for &idx in self.kind.path_arg_indexes() {
            let Some(raw) = arguments.get(idx) else {
                continue;
            };
            match inspect_path_arg(raw) {
                PathArg::Bad(reason) => {
                    return Some(CallVerdict::Deny {
                        reason: format!("workspace yolu reddedildi: {reason}"),
                    });
                }
                PathArg::Git => touches_git = true,
                PathArg::Ok => {}
            }
        }

        // Optional path on diff/log/diagnostics
        if matches!(
            self.kind,
            WorkspaceToolKind::GitDiff
                | WorkspaceToolKind::GitLog
                | WorkspaceToolKind::GetDiagnostics
        ) {
            for idx in 0..=1 {
                if let Some(raw) = arguments.get(idx) {
                    if raw.is_empty() || raw == "true" || raw == "false" {
                        continue;
                    }
                    match inspect_path_arg(raw) {
                        PathArg::Bad(reason) => {
                            return Some(CallVerdict::Deny {
                                reason: format!("workspace yolu reddedildi: {reason}"),
                            });
                        }
                        PathArg::Git => touches_git = true,
                        PathArg::Ok => {}
                    }
                }
            }
        }

        if touches_git {
            return Some(if self.kind.is_mutating() || self.kind.is_write() {
                CallVerdict::Deny {
                    reason: ".git dizini agent tarafından değiştirilemez".into(),
                }
            } else {
                CallVerdict::Ask {
                    reason: ".git içeriğini okuma (kimlik bilgisi içerebilir)".into(),
                }
            });
        }

        // Commit kalıcı geçmiş yazar: her zaman insan onayı ister.
        if self.kind == WorkspaceToolKind::GitCommit {
            return Some(CallVerdict::Ask {
                reason: "git commit kalıcı geçmişe yazar; onay gerekli".into(),
            });
        }

        // Yol temizse bile Rename/Delete her zaman insan onayı ister.
        // (Deny kararları yukarıda döndüğü için onay hattına hiç ulaşmaz.)
        if self.kind.is_mutating() {
            return Some(CallVerdict::Ask {
                reason: format!(
                    "{} yüksek riskli mutasyon; onay gerekli",
                    self.kind.tool_name()
                ),
            });
        }
        None
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        if self.kind == WorkspaceToolKind::Read {
            return self.invoke_read(&arguments);
        }
        let request = self.request(&arguments)?;
        let pre = self.journal_before(&arguments);
        let response = self
            .workspace
            .execute_tool(request)
            .map_err(|e| e.to_string())?;
        if let Some(pre) = pre {
            self.journal_after(pre);
        }
        let json = serde_json::to_string(&response)
            .map_err(|e| format!("workspace response encode failed: {e}"))?;
        Ok(truncate_output(json))
    }
}

/// Mutasyon öncesi yakalanan durum (bkz. `journal_before`).
struct JournalPre {
    path: String,
    /// `Rename` için eski yol.
    from: Option<String>,
    existed: bool,
    before: Option<String>,
}

fn parse_bool(s: &str) -> Option<bool> {
    match s.trim().to_ascii_lowercase().as_str() {
        "1" | "true" | "yes" | "on" => Some(true),
        "0" | "false" | "no" | "off" => Some(false),
        _ => None,
    }
}

fn truncate_output(s: String) -> String {
    if s.chars().count() <= MAX_OUTPUT_CHARS {
        return s;
    }
    let mut out: String = s.chars().take(MAX_OUTPUT_CHARS).collect();
    out.push_str("…[çıktı kırpıldı; daha dar yol/sorgu kullan]");
    out
}

enum PathArg {
    Ok,
    Git,
    Bad(&'static str),
}

fn inspect_path_arg(raw: &str) -> PathArg {
    if raw.contains('\0') {
        return PathArg::Bad("NUL karakteri");
    }
    let b = raw.as_bytes();
    if raw.starts_with('/') || raw.starts_with('\\') {
        return PathArg::Bad("mutlak yol");
    }
    if b.len() >= 2 && b[1] == b':' && b[0].is_ascii_alphabetic() {
        return PathArg::Bad("sürücü harfli mutlak yol");
    }
    let mut git = false;
    for comp in raw.split(['/', '\\']) {
        if comp == ".." {
            return PathArg::Bad("'..' ile üst dizine çıkış");
        }
        if comp.eq_ignore_ascii_case(".git") {
            git = true;
        }
    }
    if git { PathArg::Git } else { PathArg::Ok }
}

#[cfg(test)]
mod window_tests {
    use super::*;

    #[test]
    fn small_content_is_returned_whole() {
        let (c, w) = window_lines("a\nb\nc\n", 1, 100).unwrap();
        assert_eq!(c, "a\nb\nc\n");
        assert_eq!((w.start_line, w.end_line, w.total_lines), (1, 3, 3));
        assert!(!w.truncated);
        assert_eq!(w.next_start_line(), None);
    }

    #[test]
    fn window_stops_at_a_line_boundary_and_points_to_the_next_line() {
        let (c, w) = window_lines("aaaa\nbbbb\ncccc\n", 1, 10).unwrap();
        assert_eq!(c, "aaaa\nbbbb\n");
        assert!(w.truncated);
        assert_eq!(w.next_start_line(), Some(3));
        let (c2, w2) = window_lines("aaaa\nbbbb\ncccc\n", 3, 10).unwrap();
        assert_eq!(c2, "cccc\n");
        assert!(!w2.truncated);
    }

    #[test]
    fn an_overlong_line_is_clipped_but_progress_is_guaranteed() {
        let (c, w) = window_lines("xxxxxxxxxx\nok\n", 1, 4).unwrap();
        assert_eq!(c, "xxxx");
        assert!(w.line_clipped && w.truncated);
        assert_eq!(w.next_start_line(), Some(2), "aynı satırda takılmamalı");
    }

    #[test]
    fn empty_and_out_of_range_inputs() {
        let (c, w) = window_lines("", 1, 10).unwrap();
        assert!(c.is_empty() && !w.truncated && w.total_lines == 0);
        assert!(window_lines("a\n", 5, 10).is_err());
        // start_line 0 → 1'e yükseltilir.
        assert!(window_lines("a\n", 0, 10).is_ok());
    }

    #[test]
    fn counts_characters_not_bytes() {
        let (c, w) = window_lines("ççççç\nçç\n", 1, 5).unwrap();
        assert_eq!(c, "ççççç\n".chars().take(5).collect::<String>());
        assert!(w.truncated);
    }
}
