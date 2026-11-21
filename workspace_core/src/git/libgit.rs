//! Gömülü libgit2 arka ucu (`libgit2` özelliği): hiçbir dış süreç başlatmaz.
//!
//! Davranış, `CliGit` ile birebir aynı olacak şekilde tasarlandı:
//!   * Yapılandırma yalnızca DEPO yerelinden okunur (global/sistem config ve HOME
//!     kullanılmaz — CLI yolundaki ortam arındırmasının karşılığı).
//!   * Hook çalışmaz, imzalama yapılmaz (`--no-verify`, `gpgsign=false` karşılığı).
//!   * Yollar sabit (literal) yorumlanır; `*` gibi desenler genişletilmez.
//!
//! Worktree işlemleri henüz desteklenmez (`capabilities().worktrees == false`).

use super::backend::{unsupported, GitBackend, GitCapabilities};
use crate::error::{Result, WorkspaceError};
use crate::models::{
    GitBlameLine, GitCommit, GitDiff, GitStatus, GitStatusEntry, GitStatusKind, GitWorktree,
};
use git2::{
    BlameOptions, BranchType, ConfigLevel, DiffFormat, DiffOptions, ErrorCode, Oid, Repository,
    Signature, Status, StatusOptions,
};
use std::path::{Component, Path};

const MAX_MESSAGE_BYTES: usize = 8 * 1024;

#[derive(Debug, Default, Clone, Copy)]
pub struct Libgit2Git;

fn git_err(e: git2::Error) -> WorkspaceError {
    WorkspaceError::Git(e.message().trim().to_string())
}

fn open(root: &Path) -> Result<Repository> {
    Repository::open(root).map_err(|e| {
        if e.code() == ErrorCode::NotFound {
            WorkspaceError::NotGitRepository
        } else {
            git_err(e)
        }
    })
}

/// Yalnızca göreli ve `..`/kök içermeyen yollara izin ver.
fn check_rel(path: &str) -> Result<&Path> {
    let p = Path::new(path);
    if path.is_empty()
        || p.components().any(|c| {
            matches!(
                c,
                Component::ParentDir | Component::RootDir | Component::Prefix(_)
            )
        })
    {
        return Err(WorkspaceError::InvalidPath);
    }
    Ok(p)
}

fn head_commit(repo: &Repository) -> Option<git2::Commit<'_>> {
    repo.head().ok().and_then(|h| h.peel_to_commit().ok())
}

fn current_branch(repo: &Repository) -> Option<String> {
    match repo.head() {
        Ok(h) if h.is_branch() => h.shorthand().ok().map(str::to_string),
        Ok(_) => None, // detached HEAD
        Err(e) if e.code() == ErrorCode::UnbornBranch => repo
            .find_reference("HEAD")
            .ok()
            .and_then(|r| r.symbolic_target().ok().flatten().map(str::to_string))
            .and_then(|t| t.strip_prefix("refs/heads/").map(str::to_string)),
        Err(_) => None,
    }
}

fn ahead_behind(repo: &Repository) -> (u32, u32) {
    let Some(name) = current_branch(repo) else {
        return (0, 0);
    };
    let Ok(branch) = repo.find_branch(&name, BranchType::Local) else {
        return (0, 0);
    };
    let Ok(upstream) = branch.upstream() else {
        return (0, 0);
    };
    match (branch.get().target(), upstream.get().target()) {
        (Some(l), Some(u)) => repo
            .graph_ahead_behind(l, u)
            .map(|(a, b)| (a as u32, b as u32))
            .unwrap_or((0, 0)),
        _ => (0, 0),
    }
}

fn classify(s: Status) -> GitStatusKind {
    if s.contains(Status::WT_NEW) && !s.intersects(Status::INDEX_NEW) {
        GitStatusKind::Untracked
    } else if s.contains(Status::CONFLICTED) {
        GitStatusKind::Conflicted
    } else if s.intersects(Status::INDEX_RENAMED | Status::WT_RENAMED) {
        GitStatusKind::Renamed
    } else if s.contains(Status::INDEX_NEW) {
        GitStatusKind::Added
    } else if s.intersects(Status::INDEX_DELETED | Status::WT_DELETED) {
        GitStatusKind::Deleted
    } else if s.intersects(Status::INDEX_TYPECHANGE | Status::WT_TYPECHANGE) {
        GitStatusKind::TypeChanged
    } else if s.intersects(Status::INDEX_MODIFIED | Status::WT_MODIFIED) {
        GitStatusKind::Modified
    } else {
        GitStatusKind::Unknown
    }
}

fn index_any() -> Status {
    Status::INDEX_NEW
        | Status::INDEX_MODIFIED
        | Status::INDEX_DELETED
        | Status::INDEX_RENAMED
        | Status::INDEX_TYPECHANGE
}

fn worktree_any() -> Status {
    Status::WT_MODIFIED | Status::WT_DELETED | Status::WT_TYPECHANGE | Status::WT_RENAMED
}

fn staged_anything(repo: &Repository) -> Result<bool> {
    let mut index = repo.index().map_err(git_err)?;
    let Some(head) = head_commit(repo) else {
        // Henüz commit yok: indekste herhangi bir girdi varsa sahnelenmiş sayılır.
        return Ok(!index.is_empty());
    };
    let new_tree = index.write_tree().map_err(git_err)?;
    Ok(new_tree != head.tree_id())
}

/// Yalnızca depo-yerel yapılandırmadan kimlik oku (global config okunmaz).
fn signature(repo: &Repository) -> Signature<'static> {
    let local = repo
        .config()
        .and_then(|c| c.open_level(ConfigLevel::Local))
        .ok();
    let get = |k: &str| {
        local
            .as_ref()
            .and_then(|c| c.get_string(k).ok())
            .filter(|v| !v.trim().is_empty())
    };
    let name = get("user.name").unwrap_or_else(|| "MekanZeka".into());
    let email = get("user.email").unwrap_or_else(|| "mekanzeka@localhost".into());
    Signature::now(&name, &email)
        .or_else(|_| Signature::now("MekanZeka", "mekanzeka@localhost"))
        .expect("sabit imza geçerli")
}

fn remove_from_index(index: &mut git2::Index, path: &Path) -> Result<()> {
    if index.get_path(path, 0).is_some() {
        return index.remove_path(path).map_err(git_err);
    }
    // Silinmiş klasör: altındaki girdileri kaldır.
    let prefix = format!("{}/", path.to_string_lossy().replace('\\', "/"));
    let any = index.iter().any(|e| {
        std::str::from_utf8(&e.path)
            .map(|p| p.starts_with(&prefix))
            .unwrap_or(false)
    });
    if any {
        index.remove_dir(path, 0).map_err(git_err)
    } else {
        Err(WorkspaceError::Git(format!(
            "pathspec '{}' hiçbir dosyayla eşleşmedi",
            path.display()
        )))
    }
}

fn add_tree(repo: &Repository, index: &mut git2::Index, root: &Path, rel: &Path) -> Result<()> {
    let full = root.join(rel);
    if full.is_dir() {
        for entry in std::fs::read_dir(&full)? {
            let entry = entry?;
            let name = entry.file_name();
            if name == ".git" {
                continue;
            }
            let child = rel.join(&name);
            if repo.is_path_ignored(&child).unwrap_or(false) {
                continue;
            }
            add_tree(repo, index, root, &child)?;
        }
        Ok(())
    } else {
        index.add_path(rel).map_err(git_err)
    }
}

impl GitBackend for Libgit2Git {
    fn name(&self) -> &'static str {
        "libgit2"
    }

    fn capabilities(&self) -> GitCapabilities {
        GitCapabilities {
            spawns_process: false,
            worktrees: false,
        }
    }

    fn init(&self, root: &Path) -> Result<()> {
        Repository::init(root).map(|_| ()).map_err(git_err)
    }

    fn status(&self, root: &Path) -> Result<GitStatus> {
        let repo = open(root)?;
        let mut opts = StatusOptions::new();
        opts.include_untracked(true)
            .recurse_untracked_dirs(true)
            .include_ignored(false)
            .renames_head_to_index(true)
            .renames_index_to_workdir(true);
        let statuses = repo.statuses(Some(&mut opts)).map_err(git_err)?;

        let mut entries = Vec::new();
        for e in statuses.iter() {
            let s = e.status();
            // `Status::CURRENT` 0 bit olduğundan `contains` her zaman true döner; `is_empty` yeterli.
            if s.is_empty() || s == Status::IGNORED {
                continue;
            }
            let Ok(path) = e.path() else { continue };
            let untracked = s.contains(Status::WT_NEW) && !s.intersects(Status::INDEX_NEW);
            entries.push(GitStatusEntry {
                path: path.replace('\\', "/"),
                kind: classify(s),
                staged: !untracked && s.intersects(index_any()),
                worktree: !untracked && s.intersects(worktree_any()),
            });
        }
        let (ahead, behind) = ahead_behind(&repo);
        Ok(GitStatus {
            branch: current_branch(&repo),
            ahead,
            behind,
            entries,
            is_git_repo: true,
        })
    }

    fn diff(&self, root: &Path, staged: bool, path: Option<&str>) -> Result<GitDiff> {
        let repo = open(root)?;
        let mut opts = DiffOptions::new();
        if let Some(p) = path {
            check_rel(p)?;
            opts.pathspec(p).disable_pathspec_match(true);
        }
        let mut diff = (if staged {
            let tree = head_commit(&repo).and_then(|c| c.tree().ok());
            repo.diff_tree_to_index(tree.as_ref(), None, Some(&mut opts))
        } else {
            repo.diff_index_to_workdir(None, Some(&mut opts))
        })
        .map_err(git_err)?;
        diff.find_similar(None).map_err(git_err)?;

        // libgit2 yama çıktısı `git diff` ile aynı biçimdedir; mevcut ayrıştırıcı yeniden kullanılır.
        let mut buf: Vec<u8> = Vec::new();
        diff.print(DiffFormat::Patch, |_d, _h, line| {
            if matches!(line.origin(), '+' | '-' | ' ') {
                buf.push(line.origin() as u8);
            }
            buf.extend_from_slice(line.content());
            true
        })
        .map_err(git_err)?;
        Ok(GitDiff {
            files: super::diff::parse_unified_diff(&String::from_utf8_lossy(&buf)),
            staged,
        })
    }

    fn stage(&self, root: &Path, path: &str) -> Result<()> {
        let rel = check_rel(path)?;
        let repo = open(root)?;
        let mut index = repo.index().map_err(git_err)?;
        let full = root.join(rel);
        if full.symlink_metadata().is_ok() {
            add_tree(&repo, &mut index, root, rel)?;
        } else {
            remove_from_index(&mut index, rel)?;
        }
        index.write().map_err(git_err)
    }

    fn unstage(&self, root: &Path, path: &str) -> Result<()> {
        let rel = check_rel(path)?;
        let repo = open(root)?;
        if let Some(commit) = head_commit(&repo) {
            // Not: `reset_default` yol desenlerini glob olarak yorumlar. Çağıran
            // (`Workspace::git_unstage`) yolu önceden doğruladığı için burada yalnızca
            // gerçek çalışma alanı yolları gelir.
            return repo
                .reset_default(Some(commit.as_object()), [rel])
                .map_err(git_err);
        }
        // Henüz commit yok: HEAD'e göre sıfırlama olmaz, girdiyi indeksten çıkar.
        let mut index = repo.index().map_err(git_err)?;
        if remove_from_index(&mut index, rel).is_ok() {
            index.write().map_err(git_err)?;
        }
        Ok(())
    }

    fn commit(&self, root: &Path, message: &str) -> Result<()> {
        let message = message.trim();
        if message.is_empty() {
            return Err(WorkspaceError::Git("Commit mesajı boş olamaz.".into()));
        }
        if message.len() > MAX_MESSAGE_BYTES {
            return Err(WorkspaceError::Git("Commit mesajı çok uzun.".into()));
        }
        let repo = open(root)?;
        if !staged_anything(&repo)? {
            return Err(WorkspaceError::Git(
                "Commit edilecek hazırlanmış (staged) değişiklik yok.".into(),
            ));
        }
        let mut index = repo.index().map_err(git_err)?;
        let tree_id = index.write_tree().map_err(git_err)?;
        let tree = repo.find_tree(tree_id).map_err(git_err)?;
        let sig = signature(&repo);
        let parent = head_commit(&repo);
        let parents: Vec<&git2::Commit<'_>> = parent.iter().collect();
        repo.commit(Some("HEAD"), &sig, &sig, message, &tree, &parents)
            .map(|_| ())
            .map_err(git_err)
    }

    fn log(&self, root: &Path, max: u32, path: Option<&str>) -> Result<Vec<GitCommit>> {
        let repo = open(root)?;
        let max = max.clamp(1, 200) as usize;
        if let Some(p) = path {
            check_rel(p)?;
        }
        let mut walk = repo.revwalk().map_err(git_err)?;
        walk.set_sorting(git2::Sort::TIME).map_err(git_err)?;
        if walk.push_head().is_err() {
            return Ok(Vec::new()); // commit yok
        }
        let mut out = Vec::new();
        for oid in walk {
            let oid = oid.map_err(git_err)?;
            let commit = repo.find_commit(oid).map_err(git_err)?;
            if let Some(p) = path {
                if !touches_path(&repo, &commit, p)? {
                    continue;
                }
            }
            let author = commit.author();
            let hash = oid.to_string();
            let short_hash = commit
                .as_object()
                .short_id()
                .ok()
                .and_then(|b| b.as_str().ok().map(str::to_string))
                .unwrap_or_else(|| hash[..7.min(hash.len())].to_string());
            out.push(GitCommit {
                hash,
                short_hash,
                author: author.name().unwrap_or("").to_string(),
                email: author.email().unwrap_or("").to_string(),
                timestamp: author.when().seconds().max(0) as u64,
                subject: commit.summary().ok().flatten().unwrap_or("").to_string(),
            });
            if out.len() >= max {
                break;
            }
        }
        Ok(out)
    }

    fn blame(
        &self,
        root: &Path,
        path: &str,
        start_line: Option<u32>,
        end_line: Option<u32>,
    ) -> Result<Vec<GitBlameLine>> {
        let rel = check_rel(path)?;
        let repo = open(root)?;
        let (min, max) = match (start_line, end_line) {
            (Some(s), Some(e)) => (s.max(1), e.max(s.max(1))),
            (Some(s), None) => (s.max(1), s.max(1)), // CLI: `-L s,+1`
            _ => (1, u32::MAX),
        };
        let mut opts = BlameOptions::new();
        if max != u32::MAX {
            opts.min_line(min as usize).max_line(max as usize);
        }
        let blame = repo.blame_file(rel, Some(&mut opts)).map_err(git_err)?;
        let text = std::fs::read(root.join(rel))?;
        let text = String::from_utf8_lossy(&text);
        let lines: Vec<&str> = text.lines().collect();

        let mut out = Vec::new();
        for hunk in blame.iter() {
            let sig = hunk.final_signature();
            let id: Oid = hunk.final_commit_id();
            let summary = repo
                .find_commit(id)
                .ok()
                .and_then(|c| c.summary().ok().flatten().map(str::to_string))
                .unwrap_or_default();
            for i in 0..hunk.lines_in_hunk() {
                let line = (hunk.final_start_line() + i) as u32;
                if line < min || line > max {
                    continue;
                }
                out.push(GitBlameLine {
                    commit: id.to_string(),
                    author: sig
                        .as_ref()
                        .and_then(|s| s.name().ok())
                        .unwrap_or("")
                        .to_string(),
                    author_time: sig.as_ref().map_or(0, |s| s.when().seconds().max(0) as u64),
                    summary: summary.clone(),
                    line,
                    orig_line: (hunk.orig_start_line() + i) as u32,
                    content: lines
                        .get(line as usize - 1)
                        .map(|s| s.to_string())
                        .unwrap_or_default(),
                });
            }
        }
        out.sort_by_key(|l| l.line);
        Ok(out)
    }

    fn worktree_list(&self, _root: &Path) -> Result<Vec<GitWorktree>> {
        Err(unsupported("Worktree listeleme"))
    }

    fn worktree_add(
        &self,
        _root: &Path,
        _path: &Path,
        _branch: Option<&str>,
        _create_branch: bool,
    ) -> Result<GitWorktree> {
        Err(unsupported("Worktree ekleme"))
    }

    fn worktree_remove(&self, _root: &Path, _path: &Path, _force: bool) -> Result<()> {
        Err(unsupported("Worktree kaldırma"))
    }
}

/// `commit`, `path`'i ebeveynine göre değiştirdi mi? (kök commit: ağaçta var mı)
fn touches_path(repo: &Repository, commit: &git2::Commit<'_>, path: &str) -> Result<bool> {
    let mut opts = DiffOptions::new();
    opts.pathspec(path).disable_pathspec_match(true);
    let tree = commit.tree().map_err(git_err)?;
    let parent_tree = commit.parent(0).ok().and_then(|p| p.tree().ok());
    let diff = repo
        .diff_tree_to_tree(parent_tree.as_ref(), Some(&tree), Some(&mut opts))
        .map_err(git_err)?;
    Ok(diff.deltas().len() > 0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    fn repo() -> tempfile::TempDir {
        let dir = tempfile::tempdir().expect("tempdir");
        Repository::init(dir.path()).expect("init");
        dir
    }

    fn st(root: &Path) -> GitStatus {
        Libgit2Git.status(root).unwrap()
    }

    #[test]
    fn init_creates_a_repository_without_git_program() {
        let dir = tempfile::tempdir().unwrap();
        assert!(Libgit2Git.status(dir.path()).is_err());
        Libgit2Git.init(dir.path()).unwrap();
        assert!(dir.path().join(".git").is_dir());
        assert!(Libgit2Git.status(dir.path()).unwrap().is_git_repo);
    }

    #[test]
    fn init_creates_a_usable_repository() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path();
        assert!(matches!(
            Libgit2Git.status(root),
            Err(WorkspaceError::NotGitRepository)
        ));
        Libgit2Git.init(root).unwrap();
        assert!(root.join(".git").is_dir());
        let s = st(root);
        assert!(s.is_git_repo && s.entries.is_empty() && s.branch.is_some());
        // Yeniden init veriyi silmez.
        fs::write(root.join("a.txt"), "x\n").unwrap();
        Libgit2Git.stage(root, "a.txt").unwrap();
        Libgit2Git.init(root).unwrap();
        assert!(st(root).entries[0].staged);
    }

    #[test]
    fn not_a_repo_is_reported() {
        let dir = tempfile::tempdir().unwrap();
        assert!(matches!(
            Libgit2Git.status(dir.path()),
            Err(WorkspaceError::NotGitRepository)
        ));
    }

    #[test]
    fn status_classifies_untracked_staged_and_modified() {
        let dir = repo();
        let root = dir.path();
        let b = Libgit2Git;
        fs::write(root.join("a.txt"), "bir\n").unwrap();

        let s = st(root);
        assert_eq!(s.entries.len(), 1);
        assert_eq!(s.entries[0].kind, GitStatusKind::Untracked);
        assert!(!s.entries[0].staged && !s.entries[0].worktree);

        b.stage(root, "a.txt").unwrap();
        let s = st(root);
        assert_eq!(s.entries[0].kind, GitStatusKind::Added);
        assert!(s.entries[0].staged);

        b.commit(root, "ilk").unwrap();
        assert!(st(root).entries.is_empty());

        fs::write(root.join("a.txt"), "iki\n").unwrap();
        let s = st(root);
        assert_eq!(s.entries[0].kind, GitStatusKind::Modified);
        assert!(s.entries[0].worktree && !s.entries[0].staged);
        assert!(s.branch.is_some());
    }

    #[test]
    fn stage_unstage_commit_roundtrip() {
        let dir = repo();
        let root = dir.path();
        let b = Libgit2Git;
        fs::write(root.join("a.txt"), "merhaba\n").unwrap();

        b.stage(root, "a.txt").unwrap();
        // İlk commit öncesi unstage (HEAD yok yolu).
        b.unstage(root, "a.txt").unwrap();
        assert_eq!(st(root).entries[0].kind, GitStatusKind::Untracked);

        b.stage(root, "a.txt").unwrap();
        b.commit(root, "ilk commit").unwrap();

        fs::write(root.join("a.txt"), "değişti\n").unwrap();
        b.stage(root, "a.txt").unwrap();
        assert!(st(root).entries[0].staged);
        b.unstage(root, "a.txt").unwrap(); // HEAD var yolu
        assert!(!st(root).entries[0].staged);
    }

    #[test]
    fn stage_handles_deleted_file_and_directory() {
        let dir = repo();
        let root = dir.path();
        let b = Libgit2Git;
        fs::create_dir(root.join("d")).unwrap();
        fs::write(root.join("d/x.txt"), "x\n").unwrap();
        fs::write(root.join("b.txt"), "b\n").unwrap();
        b.stage(root, "d").unwrap(); // klasör
        b.stage(root, "b.txt").unwrap();
        b.commit(root, "ekle").unwrap();

        fs::remove_file(root.join("b.txt")).unwrap();
        b.stage(root, "b.txt").unwrap();
        let s = st(root);
        assert!(s
            .entries
            .iter()
            .any(|e| e.path == "b.txt" && e.kind == GitStatusKind::Deleted && e.staged));

        fs::remove_dir_all(root.join("d")).unwrap();
        b.stage(root, "d").unwrap();
        assert!(st(root)
            .entries
            .iter()
            .any(|e| e.path == "d/x.txt" && e.kind == GitStatusKind::Deleted));
    }

    #[test]
    fn commit_rejects_empty_message_and_empty_index() {
        let dir = repo();
        let root = dir.path();
        assert!(Libgit2Git.commit(root, "   ").is_err());
        let err = Libgit2Git.commit(root, "bos").unwrap_err().to_string();
        assert!(err.contains("staged"), "{err}");
    }

    #[test]
    fn glob_patterns_are_not_expanded() {
        let dir = repo();
        let root = dir.path();
        fs::write(root.join("a.txt"), "a\n").unwrap();
        fs::write(root.join("b.txt"), "b\n").unwrap();
        assert!(Libgit2Git.stage(root, "*.txt").is_err());
        assert!(st(root).entries.iter().all(|e| !e.staged));
    }

    #[test]
    fn dash_prefixed_filename_and_traversal() {
        let dir = repo();
        let root = dir.path();
        fs::write(root.join("-rf"), "x\n").unwrap();
        Libgit2Git.stage(root, "-rf").unwrap();
        assert!(st(root).entries[0].staged);
        assert!(matches!(
            Libgit2Git.stage(root, "../dis"),
            Err(WorkspaceError::InvalidPath)
        ));
    }

    #[test]
    fn log_respects_max_and_path_filter() {
        let dir = repo();
        let root = dir.path();
        let b = Libgit2Git;
        assert!(b.log(root, 10, None).unwrap().is_empty()); // commit yok
        for (f, m) in [("a.txt", "bir"), ("b.txt", "iki"), ("a.txt", "uc")] {
            fs::write(root.join(f), format!("{m}\n")).unwrap();
            b.stage(root, f).unwrap();
            b.commit(root, m).unwrap();
        }
        let all = b.log(root, 10, None).unwrap();
        assert_eq!(all.len(), 3);
        assert_eq!(all[0].subject, "uc");
        assert_eq!(all[0].author, "MekanZeka");
        assert_eq!(b.log(root, 2, None).unwrap().len(), 2);
        let only_a = b.log(root, 10, Some("a.txt")).unwrap();
        assert_eq!(only_a.len(), 2);
    }

    #[test]
    fn diff_unstaged_and_staged() {
        let dir = repo();
        let root = dir.path();
        let b = Libgit2Git;
        fs::write(root.join("a.txt"), "bir\niki\n").unwrap();
        b.stage(root, "a.txt").unwrap();
        b.commit(root, "ilk").unwrap();

        fs::write(root.join("a.txt"), "bir\nUC\n").unwrap();
        let d = b.diff(root, false, None).unwrap();
        assert_eq!(d.files.len(), 1);
        assert_eq!(d.files[0].path, "a.txt");
        assert_eq!(d.files[0].hunks.len(), 1);
        assert!(d.files[0].hunks[0].lines.iter().any(|l| l == "+UC"));
        assert!(b.diff(root, true, None).unwrap().files.is_empty());

        b.stage(root, "a.txt").unwrap();
        assert_eq!(b.diff(root, true, Some("a.txt")).unwrap().files.len(), 1);
    }

    #[test]
    fn blame_attributes_lines() {
        let dir = repo();
        let root = dir.path();
        let b = Libgit2Git;
        fs::write(root.join("a.txt"), "bir\niki\n").unwrap();
        b.stage(root, "a.txt").unwrap();
        b.commit(root, "ilk").unwrap();
        let lines = b.blame(root, "a.txt", None, None).unwrap();
        assert_eq!(lines.len(), 2);
        assert_eq!(lines[1].content, "iki");
        assert_eq!(lines[0].summary, "ilk");
        let one = b.blame(root, "a.txt", Some(2), None).unwrap();
        assert_eq!(one.len(), 1);
        assert_eq!(one[0].line, 2);
    }

    #[test]
    fn worktrees_are_reported_unsupported() {
        let dir = repo();
        assert!(Libgit2Git.worktree_list(dir.path()).is_err());
        assert!(!Libgit2Git.capabilities().worktrees);
    }
}
