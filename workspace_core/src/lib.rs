//! MekanZeka Workspace Engine — coding-agent workspace core.
//!
//! Capabilities:
//!   * guarded filesystem (path_guard: traversal, symlink, `.git` protection)
//!   * atomic documents with monotonic versioning + content hash
//!   * incremental full-text + regex search index
//!   * heuristic symbol index (tree-sitter ready via feature)
//!   * file metadata (mtime, size, hash, language)
//!   * watcher integration with coalesce/debounce
//!   * git status / diff / worktree (scrubbed environment)
//!   * LSP abstraction + diagnostics cache + code-action text edits
//!
//! Security boundary: this crate does NOT decide permissions; it only offers
//! safe primitives. Authorization lives in the host SecurityGovernor.

mod atomic;
mod error;
mod git;
mod index;
pub mod lint;
pub mod lsp;
mod models;
mod path_guard;
#[cfg(unix)]
mod securefs;
mod symbols;
mod tools;
mod trigram;
#[cfg(feature = "watcher")]
mod watcher;

pub use error::{Result, WorkspaceError};
pub use git::{cli_available, default_backend, CliGit, GitBackend, GitCapabilities};
pub use lsp::config::{
    parse_config as parse_lsp_config, LspServerConfig, CONFIG_PATH as LSP_CONFIG_PATH,
};
pub use lsp::StdioLanguageServer;
pub use models::*;
pub use symbols::{SharedSymbolRegistry, SymbolParser, SymbolRegistry};
pub use tools::{PatchEdit, WorkspaceToolRequest, WorkspaceToolResponse};
#[cfg(feature = "watcher")]
pub use watcher::{coalesce_events, Debouncer, WorkspaceWatcher};

#[cfg(not(unix))]
use atomic::atomic_write;
use ignore::gitignore::{Gitignore, GitignoreBuilder};
use index::{content_hash, detect_language, WorkspaceIndex};
use std::fs::{self, File};
use std::io::{self, Read};
use std::path::{Path, PathBuf};
use std::sync::{Arc, RwLock};
use walkdir::WalkDir;

/// Tek yazma işleminin içerik üst sınırı.
pub const MAX_WRITE_BYTES: usize = 8 * 1024 * 1024;
/// Yerleşik denetleyicinin tarayacağı en büyük dosya.
pub const LINT_MAX_BYTES: usize = 2 * 1024 * 1024;
/// Dışarıdan içe aktarılan tek dosyanın üst sınırı.
pub const MAX_IMPORT_BYTES: u64 = 25 * 1024 * 1024;

pub struct Workspace {
    root: PathBuf,
    ignore: Gitignore,
    index: Arc<RwLock<WorkspaceIndex>>,
    /// Optional LSP registry (host wires concrete servers).
    lsp: Arc<RwLock<lsp::LspRegistry>>,
    /// LSP belge sürümleri için artan sayaç (tamamlama/hover öncesi senkron).
    lsp_version: std::sync::atomic::AtomicU64,
    symbols: crate::symbols::SharedSymbolRegistry,
    /// Git arka ucu (CLI veya gömülü libgit2).
    git: Arc<dyn GitBackend>,
}

/// `securefs` hatasını çalışma alanı hatasına çevirir. `src_s`: kaynak/tek yol,
/// `dst_s`: hedef yol (yalnız `rename`'de farklıdır).
#[cfg(unix)]
fn map_secure(e: securefs::SecureError, src_s: &str, dst_s: &str) -> WorkspaceError {
    use securefs::SecureError;
    match e {
        SecureError::Outside => WorkspaceError::PathOutsideRoot,
        SecureError::NotDirectory => WorkspaceError::NotDirectory,
        SecureError::AlreadyExists => WorkspaceError::AlreadyExists(dst_s.into()),
        SecureError::NotFound => WorkspaceError::NotFound(src_s.into()),
        SecureError::Io(e) if e.kind() == io::ErrorKind::NotFound => {
            WorkspaceError::NotFound(src_s.into())
        }
        SecureError::Io(e) => e.into(),
    }
}

impl Workspace {
    pub fn open(root: impl AsRef<Path>) -> Result<Self> {
        Self::open_with_git(root, git::default_backend())
    }

    /// Belirli bir git arka ucuyla aç (testler, mağaza sürümleri, ana bilgisayar seçimi).
    pub fn open_with_git(root: impl AsRef<Path>, git: Arc<dyn GitBackend>) -> Result<Self> {
        let root = fs::canonicalize(root).map_err(|_| WorkspaceError::RootMissing)?;
        if !root.is_dir() {
            return Err(WorkspaceError::NotDirectory);
        }
        let ignore = load_ignore(&root)?;
        let index = WorkspaceIndex::build(&root, &ignore)?;
        let symbols = crate::symbols::new_shared_registry();
        {
            // share registry with index for parser-backed extraction
            // (index already built with heuristic; next updates use registry)
        }
        let mut index = index;
        index.set_symbol_registry(symbols.clone());
        Ok(Self {
            root,
            ignore,
            index: Arc::new(RwLock::new(index)),
            lsp: Arc::new(RwLock::new(lsp::LspRegistry::new())),
            lsp_version: std::sync::atomic::AtomicU64::new(1),
            symbols,
            git,
        })
    }

    /// Etkin git arka ucunun yetenekleri (UI/agent eylemleri buna göre açılır).
    pub fn git_capabilities(&self) -> GitCapabilities {
        self.git.capabilities()
    }

    /// Etkin git arka ucunun adı: `"cli"` veya `"libgit2"`.
    pub fn git_backend_name(&self) -> &'static str {
        self.git.name()
    }

    pub fn info(&self) -> WorkspaceInfo {
        WorkspaceInfo {
            root: self.root.to_string_lossy().into_owned(),
            name: self
                .root
                .file_name()
                .and_then(|s| s.to_str())
                .unwrap_or("workspace")
                .into(),
        }
    }

    pub fn root(&self) -> &Path {
        &self.root
    }

    #[cfg(feature = "watcher")]
    pub fn start_watcher(&self) -> Result<WorkspaceWatcher> {
        WorkspaceWatcher::start(self.root.clone())
    }

    /// Access LSP registry for host to register language servers.
    pub fn lsp_registry(&self) -> Arc<RwLock<lsp::LspRegistry>> {
        self.lsp.clone()
    }

    pub fn symbol_registry(&self) -> crate::symbols::SharedSymbolRegistry {
        self.symbols.clone()
    }

    /// Register a symbol parser (e.g. tree-sitter backed) and rebuild index.
    pub fn register_symbol_parser(
        &self,
        parser: std::sync::Arc<dyn crate::symbols::SymbolParser>,
    ) -> Result<()> {
        self.symbols
            .write()
            .map_err(|_| WorkspaceError::Symbol("registry lock poisoned".into()))?
            .register(parser);
        self.refresh_index()
    }

    fn index_read(&self) -> Result<std::sync::RwLockReadGuard<'_, WorkspaceIndex>> {
        self.index
            .read()
            .map_err(|_| WorkspaceError::Watcher("index lock poisoned".into()))
    }

    fn index_write(&self) -> Result<std::sync::RwLockWriteGuard<'_, WorkspaceIndex>> {
        self.index
            .write()
            .map_err(|_| WorkspaceError::Watcher("index lock poisoned".into()))
    }

    pub fn index_file_count(&self) -> Result<usize> {
        Ok(self.index_read()?.len())
    }

    pub fn refresh_index(&self) -> Result<()> {
        // Preserve versions across full rebuild
        let versions: std::collections::HashMap<String, u64> = {
            let idx = self.index_read()?;
            idx.all_metadata()
                .into_iter()
                .filter(|m| m.version > 0)
                .map(|m| (m.path, m.version))
                .collect()
        };
        let mut fresh = WorkspaceIndex::build(&self.root, &self.ignore)?;
        for (path, ver) in versions {
            fresh.set_version(&path, ver);
        }
        *self.index_write()? = fresh;
        Ok(())
    }

    /// Incremental single-path refresh (preferred over full rebuild).
    pub fn refresh_one(&self, relative: &str) -> Result<()> {
        self.index_write()?
            .update(&self.root, relative, &self.ignore);
        Ok(())
    }

    /// Apply a coalesced watch event to the incremental index.
    pub fn apply_watch_event(&self, event: &WorkspaceWatchEvent) -> Result<()> {
        let mut i = self.index_write()?;
        if let Some(old) = &event.old_path {
            i.remove(old);
        }
        match event.kind {
            WatchEventKind::Removed => {
                i.remove(&event.path);
            }
            WatchEventKind::Other if event.path.is_empty() => {}
            _ => {
                if !event.path.is_empty() {
                    i.update(&self.root, &event.path, &self.ignore);
                }
            }
        }
        Ok(())
    }

    /// Apply a batch of coalesced watch events.
    pub fn apply_watch_events(&self, events: &[WorkspaceWatchEvent]) -> Result<()> {
        for ev in events {
            self.apply_watch_event(ev)?;
        }
        Ok(())
    }

    // ── path resolution ──────────────────────────────────────

    fn resolve(&self, relative: &str) -> Result<PathBuf> {
        Ok(path_guard::resolve(&self.root, relative, true)?.full)
    }

    fn resolve_mutable_nofollow(&self, relative: &str) -> Result<PathBuf> {
        self.guard_mutation(relative, false)
    }

    fn guard_mutation(&self, relative: &str, follow_final: bool) -> Result<PathBuf> {
        Ok(self
            .root
            .join(self.guard_mutation_rel(relative, follow_final)?))
    }

    /// Doğrulanmış, normalize GÖRELİ yol (fd-göreli yazma bununla çalışır).
    fn guard_mutation_rel(&self, relative: &str, follow_final: bool) -> Result<PathBuf> {
        let r = path_guard::resolve(&self.root, relative, follow_final)?;
        if r.is_root() {
            return Err(WorkspaceError::InvalidPath);
        }
        if path_guard::is_protected(&r.rel) {
            return Err(WorkspaceError::Protected(relative.replace('\\', "/")));
        }
        Ok(r.rel)
    }

    /// Güvenli yazma. Unix: `securefs` (openat, symlink izlemez, TOCTOU'ya kapalı).
    /// Diğer platformlar: yol-tabanlı `atomic_write` (belgelenmiş sınır).
    #[cfg(unix)]
    fn fs_write(
        &self,
        rel: &Path,
        display: &str,
        reader: &mut dyn Read,
        exclusive: bool,
    ) -> Result<()> {
        use securefs::WriteMode;
        let mode = if exclusive {
            WriteMode::CreateNew
        } else {
            WriteMode::Replace
        };
        securefs::write_from_reader(&self.root, rel, reader, mode)
            .map_err(|e| map_secure(e, display, display))
    }

    #[cfg(not(unix))]
    fn fs_write(
        &self,
        rel: &Path,
        display: &str,
        reader: &mut dyn Read,
        exclusive: bool,
    ) -> Result<()> {
        let full = self.root.join(rel);
        if exclusive && fs::symlink_metadata(&full).is_ok() {
            return Err(WorkspaceError::AlreadyExists(display.into()));
        }
        let mut buf = Vec::new();
        reader.read_to_end(&mut buf)?;
        atomic_write(&full, &buf)
    }

    #[cfg(unix)]
    fn fs_mkdir(&self, rel: &Path, display: &str) -> Result<()> {
        securefs::mkdir(&self.root, rel).map_err(|e| map_secure(e, display, display))
    }

    #[cfg(unix)]
    fn fs_rename(&self, from: &Path, to: &Path, from_s: &str, to_s: &str) -> Result<()> {
        securefs::rename(&self.root, from, to).map_err(|e| map_secure(e, from_s, to_s))
    }

    #[cfg(not(unix))]
    fn fs_rename(&self, from: &Path, to: &Path, from_s: &str, to_s: &str) -> Result<()> {
        let (a, b) = (self.root.join(from), self.root.join(to));
        if fs::symlink_metadata(&a).is_err() {
            return Err(WorkspaceError::NotFound(from_s.into()));
        }
        if fs::symlink_metadata(&b).is_ok() {
            return Err(WorkspaceError::AlreadyExists(to_s.into()));
        }
        if let Some(p) = b.parent() {
            fs::create_dir_all(p)?;
        }
        fs::rename(&a, &b)?;
        Ok(())
    }

    #[cfg(unix)]
    fn fs_remove(&self, rel: &Path, display: &str) -> Result<()> {
        securefs::remove(&self.root, rel).map_err(|e| map_secure(e, display, display))
    }

    #[cfg(not(unix))]
    fn fs_remove(&self, rel: &Path, display: &str) -> Result<()> {
        let p = self.root.join(rel);
        let m = fs::symlink_metadata(&p).map_err(|e| {
            if e.kind() == io::ErrorKind::NotFound {
                WorkspaceError::NotFound(display.into())
            } else {
                e.into()
            }
        })?;
        if m.is_dir() {
            fs::remove_dir_all(p)?;
        } else {
            fs::remove_file(p)?;
        }
        Ok(())
    }

    #[cfg(not(unix))]
    fn fs_mkdir(&self, rel: &Path, display: &str) -> Result<()> {
        let full = self.root.join(rel);
        if fs::symlink_metadata(&full).is_ok() {
            return Err(WorkspaceError::AlreadyExists(display.into()));
        }
        fs::create_dir_all(&full)?;
        Ok(())
    }

    fn rel(&self, p: &Path) -> String {
        p.strip_prefix(&self.root)
            .unwrap_or(p)
            .to_string_lossy()
            .replace('\\', "/")
    }

    fn ignored(&self, p: &Path, d: bool) -> bool {
        self.ignore.matched_path_or_any_parents(p, d).is_ignore()
    }

    // ── read ─────────────────────────────────────────────────

    pub fn tree(
        &self,
        relative: &str,
        depth: usize,
        include_hidden: bool,
    ) -> Result<Vec<WorkspaceEntry>> {
        let root = self.resolve(relative)?;
        if !root.is_dir() {
            return Err(WorkspaceError::NotDirectory);
        }
        let mut out = Vec::new();
        for item in WalkDir::new(&root)
            .min_depth(1)
            .max_depth(depth.saturating_add(1))
            .follow_links(false)
            .into_iter()
            .filter_map(|x| x.ok())
        {
            let p = item.path();
            let name = p.file_name().and_then(|x| x.to_str()).unwrap_or("");
            if !include_hidden && name.starts_with('.') {
                continue;
            }
            let kind = if item.file_type().is_dir() {
                EntryKind::Directory
            } else if item.file_type().is_symlink() {
                EntryKind::Symlink
            } else {
                EntryKind::File
            };
            let size = if kind == EntryKind::File {
                item.metadata().map(|m| m.len()).unwrap_or(0)
            } else {
                0
            };
            out.push(WorkspaceEntry {
                path: self.rel(p),
                name: name.into(),
                kind,
                size,
                hidden: name.starts_with('.'),
                ignored: self.ignored(p, kind == EntryKind::Directory),
            });
        }
        out.sort_by(|a, b| a.path.cmp(&b.path));
        Ok(out)
    }

    pub fn read_file(&self, relative: &str, max_bytes: usize) -> Result<FileDocument> {
        let path = self.resolve(relative)?;
        let meta = fs::metadata(&path).map_err(|e| {
            if e.kind() == io::ErrorKind::NotFound {
                WorkspaceError::NotFound(relative.into())
            } else {
                e.into()
            }
        })?;
        if meta.is_dir() {
            return Err(WorkspaceError::IsDirectory);
        }
        if meta.len() > max_bytes as u64 {
            return Err(WorkspaceError::TooLarge { limit: max_bytes });
        }
        let mut f = File::open(&path)?;
        let mut bytes = Vec::new();
        f.read_to_end(&mut bytes)?;
        // Geçersiz UTF-8 ya da NUL içeren dosya metin değildir; ham Io hatası
        // yerine NotText döner (arayüz bunu anlaşılır mesaja çevirir).
        let buf = String::from_utf8(bytes).map_err(|_| WorkspaceError::NotText)?;
        if buf.contains('\0') {
            return Err(WorkspaceError::NotText);
        }
        let version = self.document_version(relative).unwrap_or(0);
        let hash = content_hash(buf.as_bytes());
        let language = detect_language(&path);
        let readonly = meta.permissions().readonly();
        Ok(FileDocument {
            path: relative.replace('\\', "/"),
            size: buf.len() as u64,
            content: buf,
            readonly,
            version,
            content_hash: hash,
            language,
        })
    }

    pub fn document_version(&self, relative: &str) -> Result<u64> {
        self.detect_external_change(relative)?;
        Ok(self.index_read()?.get_version(relative))
    }

    /// Dosya API dışında (agent, editör, başka süreç) değiştiyse indeksi
    /// tazeler ve sürümü artırır. Watcher çalışmıyorsa sürüm tabanlı
    /// çakışma denetimi (`expected_version`) aksi halde hiç tetiklenmezdi.
    /// Yalnızca indekslenmiş dosyalar için çalışır; okunamayan dosya sessizce atlanır.
    fn detect_external_change(&self, relative: &str) -> Result<()> {
        let Ok(path) = self.resolve(relative) else {
            return Ok(());
        };
        let Ok(bytes) = fs::read(&path) else {
            return Ok(());
        };
        let indexed_hash = self
            .index_read()?
            .metadata(relative)
            .map(|m| m.content_hash);
        if let Some(h) = indexed_hash {
            if h != content_hash(&bytes) {
                let mut idx = self.index_write()?;
                idx.update(&self.root, relative, &self.ignore);
                idx.bump_version(relative);
            }
        }
        Ok(())
    }

    pub fn file_metadata(&self, relative: &str) -> Result<Option<FileMetadata>> {
        Ok(self.index_read()?.metadata(relative))
    }

    pub fn list_metadata(&self) -> Result<Vec<FileMetadata>> {
        Ok(self.index_read()?.all_metadata())
    }

    // ── write ────────────────────────────────────────────────

    pub fn write_file(&self, relative: &str, content: &str) -> Result<FileDocument> {
        if content.len() > MAX_WRITE_BYTES {
            return Err(WorkspaceError::TooLarge {
                limit: MAX_WRITE_BYTES,
            });
        }
        let rel = self.guard_mutation_rel(relative, true)?;
        let path = self.root.join(&rel);
        self.fs_write(&rel, relative, &mut content.as_bytes(), false)?;

        let version = {
            let mut idx = self.index_write()?;
            idx.update(&self.root, relative, &self.ignore);
            idx.bump_version(relative)
        };

        let hash = content_hash(content.as_bytes());
        let language = detect_language(&path);

        // Notify LSP if registered
        if let Ok(mut reg) = self.lsp.write() {
            if let Some(ref lang) = language {
                let _ = reg.did_change(relative, lang, content, version);
            }
        }

        Ok(FileDocument {
            path: relative.replace('\\', "/"),
            content: content.to_owned(),
            size: content.len() as u64,
            readonly: false,
            version,
            content_hash: hash,
            language,
        })
    }

    pub fn create_file(&self, relative: &str) -> Result<CreateResult> {
        let rel = self.guard_mutation_rel(relative, true)?;
        self.fs_write(&rel, relative, &mut io::empty(), true)?;
        self.refresh_one(relative)?;
        Ok(CreateResult {
            path: relative.replace('\\', "/"),
            kind: EntryKind::File,
        })
    }

    pub fn create_dir(&self, relative: &str) -> Result<CreateResult> {
        let rel = self.guard_mutation_rel(relative, true)?;
        self.fs_mkdir(&rel, relative)?;
        Ok(CreateResult {
            path: relative.replace('\\', "/"),
            kind: EntryKind::Directory,
        })
    }

    /// Host bridge uyumu: `import_external` → `import_file`.
    pub fn import_external(&self, source: &Path, dest_relative: &str) -> Result<CreateResult> {
        self.import_file(source, dest_relative)
    }

    pub fn import_file(&self, source: &Path, dest_relative: &str) -> Result<CreateResult> {
        let meta = fs::metadata(source)?;
        if !meta.is_file() {
            return Err(WorkspaceError::NotDirectory);
        }
        if meta.len() > MAX_IMPORT_BYTES {
            return Err(WorkspaceError::TooLarge {
                limit: MAX_IMPORT_BYTES as usize,
            });
        }
        let rel = self.guard_mutation_rel(dest_relative, true)?;
        let mut src = File::open(source)?;
        self.fs_write(&rel, dest_relative, &mut src, true)?;
        self.refresh_one(dest_relative)?;
        Ok(CreateResult {
            path: dest_relative.replace('\\', "/"),
            kind: EntryKind::File,
        })
    }

    pub fn rename(&self, from: &str, to: &str) -> Result<()> {
        let a = self.guard_mutation_rel(from, false)?;
        let b = self.guard_mutation_rel(to, true)?;
        self.fs_rename(&a, &b, from, to)?;
        // Incremental: remove old, index new
        {
            let mut idx = self.index_write()?;
            idx.remove(from);
            idx.update(&self.root, to, &self.ignore);
        }
        Ok(())
    }

    pub fn delete(&self, r: &str) -> Result<()> {
        let rel = self.guard_mutation_rel(r, false)?;
        self.fs_remove(&rel, r)?;
        self.index_write()?.remove(r);
        Ok(())
    }

    // ── search / symbols ─────────────────────────────────────

    pub fn search(&self, o: SearchOptions) -> Result<Vec<SearchMatch>> {
        self.index_read()?.search(&o)
    }

    pub fn find_symbols(&self, query: SymbolQuery) -> Result<Vec<Symbol>> {
        Ok(self.index_read()?.symbols(&query))
    }

    pub fn file_symbols(&self, relative: &str) -> Result<Vec<Symbol>> {
        Ok(self.index_read()?.symbols_in_file(relative))
    }

    // ── git ──────────────────────────────────────────────────

    pub fn git_status(&self) -> Result<GitStatus> {
        match self.git.status(&self.root) {
            Ok(s) => Ok(s),
            Err(WorkspaceError::NotGitRepository) => Ok(GitStatus {
                is_git_repo: false,
                ..Default::default()
            }),
            Err(e) => Err(e),
        }
    }

    pub fn git_diff(&self, staged: bool, path: Option<&str>) -> Result<GitDiff> {
        self.git.diff(&self.root, staged, path)
    }

    /// Dosyayı git sahnesine al. Yol doğrulanır; `.git` korumalıdır.
    pub fn git_stage(&self, relative: &str) -> Result<()> {
        let rel = self.git_pathspec(relative)?;
        self.git.stage(&self.root, &rel)
    }

    /// Dosyanın sahnelenmiş değişikliğini geri al.
    pub fn git_unstage(&self, relative: &str) -> Result<()> {
        let rel = self.git_pathspec(relative)?;
        self.git.unstage(&self.root, &rel)
    }

    /// Sahnelenmiş değişikliklerle commit oluştur.
    pub fn git_commit(&self, message: &str) -> Result<()> {
        self.git.commit(&self.root, message)
    }

    fn git_pathspec(&self, relative: &str) -> Result<String> {
        let full = self.resolve_mutable_nofollow(relative)?;
        Ok(self.rel(&full))
    }

    pub fn git_worktree_list(&self) -> Result<Vec<GitWorktree>> {
        self.git.worktree_list(&self.root)
    }

    pub fn git_worktree_add(
        &self,
        path: &Path,
        branch: Option<&str>,
        create_branch: bool,
    ) -> Result<GitWorktree> {
        self.git
            .worktree_add(&self.root, path, branch, create_branch)
    }

    pub fn git_worktree_remove(&self, path: &Path, force: bool) -> Result<()> {
        self.git.worktree_remove(&self.root, path, force)
    }

    pub fn git_blame(
        &self,
        path: &str,
        start_line: Option<u32>,
        end_line: Option<u32>,
    ) -> Result<Vec<GitBlameLine>> {
        // path must resolve inside workspace
        let _ = self.resolve(path)?;
        self.git.blame(&self.root, path, start_line, end_line)
    }

    pub fn git_log(&self, max: u32, path: Option<&str>) -> Result<Vec<GitCommit>> {
        if let Some(p) = path {
            let _ = self.resolve(p)?;
        }
        self.git.log(&self.root, max, path)
    }

    // ── diagnostics ──────────────────────────────────────────

    pub fn get_diagnostics(&self, path: Option<&str>) -> Result<Vec<Diagnostic>> {
        self.lsp
            .read()
            .map_err(|_| WorkspaceError::Lsp("lsp lock poisoned".into()))?
            .get_diagnostics(path)
    }

    /// Bir dosya için "Problems" listesi: yerleşik söz dizimi denetimi (sunucusuz,
    /// her platformda) + varsa LSP önbelleği. Metin olmayan / çok büyük dosyada
    /// boş döner; kök dışı yol gibi gerçek hatalar yayılır.
    pub fn problems_for(&self, path: &str) -> Result<Vec<Diagnostic>> {
        let mut out = match self.read_file(path, LINT_MAX_BYTES) {
            Ok(doc) => {
                self.sync_lsp_document(&doc);
                lint::check(&doc.path, &doc.content)
            }
            Err(WorkspaceError::NotText | WorkspaceError::TooLarge { .. }) => Vec::new(),
            Err(e) => return Err(e),
        };
        out.extend(self.get_diagnostics(Some(path))?);
        Ok(out)
    }

    /// Dosyanın sunucusu varsa güncel metni ona bildirir (tanılar sunucudan
    /// asenkron gelir ve önbelleğe yazılır). Kilit meşgulse atlanır: Problems
    /// çağrısı hiçbir zaman sunucuyu beklemez.
    fn sync_lsp_document(&self, doc: &FileDocument) {
        let Some(lang) = detect_language(Path::new(&doc.path)) else {
            return;
        };
        if let Ok(mut reg) = self.lsp.try_write() {
            if reg.has_server_for(&lang) {
                let _ = reg.did_change(&doc.path, &lang, &doc.content, doc.version);
            }
        }
    }

    /// `.yoza/lsp.json` içindeki sunucuları başlatır (varsa öncekileri kapatır).
    /// **Yalnızca kullanıcı onayıyla çağrılmalı**: yapılandırma depodan gelebilir
    /// ve komut çalıştırır. Her sunucu için bir durum raporu döner.
    pub fn start_language_servers(&self) -> Vec<LspStartReport> {
        self.stop_language_servers();
        let cfg_path = self.root.join(LSP_CONFIG_PATH);
        let text = match fs::read_to_string(&cfg_path) {
            Ok(t) => t,
            Err(e) => {
                return vec![LspStartReport::failed(
                    LSP_CONFIG_PATH,
                    format!("{LSP_CONFIG_PATH} okunamadı: {e}"),
                )]
            }
        };
        let configs = match parse_lsp_config(&text) {
            Ok(c) => c,
            Err(e) => return vec![LspStartReport::failed(LSP_CONFIG_PATH, e)],
        };
        let sink = match self.lsp.read() {
            Ok(r) => r.diagnostics_store(),
            Err(_) => return vec![LspStartReport::failed(LSP_CONFIG_PATH, "lsp kilidi bozuk")],
        };
        let mut reports = Vec::new();
        for c in configs {
            // Dil kimlikleri `&'static str` ister; yapılandırma birkaç kısa metindir,
            // sızdırılan bellek her başlatmada küçük ve sınırlıdır.
            let langs: Vec<&'static str> = c
                .languages
                .iter()
                .map(|l| &*Box::leak(l.clone().into_boxed_str()))
                .collect();
            let mut server = StdioLanguageServer::new(&langs, c.command.clone(), c.args.clone())
                .with_diagnostics_sink(sink.clone());
            match lsp::LanguageServer::initialize(&mut server, &self.root) {
                Ok(()) => {
                    if let Ok(mut reg) = self.lsp.write() {
                        reg.register(Box::new(server));
                        reports.push(LspStartReport::ok(&c.name, &c.languages));
                    }
                }
                Err(e) => reports.push(LspStartReport::failed(&c.name, e.to_string())),
            }
        }
        reports
    }

    /// Kaydedilmemiş metni sunucuya bildirip `f` ile istek yapar. Dosyanın dili için
    /// sunucu yoksa `empty` döner. `line`/`character` 0 tabanlıdır (LSP).
    fn with_lsp<T>(
        &self,
        path: &str,
        content: &str,
        empty: T,
        f: impl FnOnce(&mut lsp::LspRegistry, &str) -> Result<T>,
    ) -> Result<T> {
        let _ = self.resolve(path)?;
        let Some(lang) = detect_language(Path::new(path)) else {
            return Ok(empty);
        };
        let mut reg = self
            .lsp
            .write()
            .map_err(|_| WorkspaceError::Lsp("lsp lock poisoned".into()))?;
        if !reg.has_server_for(&lang) {
            return Ok(empty);
        }
        let norm = path.replace('\\', "/");
        let v = self
            .lsp_version
            .fetch_add(1, std::sync::atomic::Ordering::SeqCst)
            + 1;
        reg.did_change(&norm, &lang, content, v)?;
        f(&mut reg, &lang)
    }

    /// İmleç altındaki sembolün bilgisi (sunucu yoksa `None`).
    pub fn lsp_hover(
        &self,
        path: &str,
        content: &str,
        line: u32,
        character: u32,
    ) -> Result<Option<String>> {
        let norm = path.replace('\\', "/");
        self.with_lsp(path, content, None, |reg, lang| {
            reg.hover(&norm, lang, lsp::Position { line, character })
        })
    }

    /// Tanım konumları: (dosya yolu, 1 tabanlı aralık). Sunucu yoksa boş.
    pub fn lsp_definition(
        &self,
        path: &str,
        content: &str,
        line: u32,
        character: u32,
    ) -> Result<Vec<(String, TextRange)>> {
        let norm = path.replace('\\', "/");
        self.with_lsp(path, content, Vec::new(), |reg, lang| {
            reg.definitions(&norm, lang, lsp::Position { line, character })
        })
    }

    /// Tamamlama önerileri (sunucu yoksa boş).
    pub fn lsp_completion(
        &self,
        path: &str,
        content: &str,
        line: u32,
        character: u32,
    ) -> Result<Vec<lsp::CompletionItem>> {
        let norm = path.replace('\\', "/");
        self.with_lsp(path, content, Vec::new(), |reg, lang| {
            reg.completion(&norm, lang, lsp::Position { line, character })
        })
    }

    /// Çalışan dil sunucularını kapatır.
    pub fn stop_language_servers(&self) {
        if let Ok(mut reg) = self.lsp.write() {
            reg.stop_all();
        }
    }

    /// Kayıtlı (çalışan) dil sunucusu sayısı.
    pub fn language_server_count(&self) -> usize {
        self.lsp.read().map(|r| r.len()).unwrap_or(0)
    }

    pub fn set_diagnostics(&self, path: &str, diags: Vec<Diagnostic>) -> Result<()> {
        let reg = self
            .lsp
            .read()
            .map_err(|_| WorkspaceError::Lsp("lsp lock poisoned".into()))?;
        let store = reg.diagnostics_store();
        store
            .write()
            .map_err(|_| WorkspaceError::Lsp("diagnostics lock poisoned".into()))?
            .set(path, diags);
        Ok(())
    }
}

/// `start_language_servers` sonucu (sunucu başına).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LspStartReport {
    pub name: String,
    pub ok: bool,
    /// Başarıda diller, hatada açıklama.
    pub detail: String,
}

impl LspStartReport {
    fn ok(name: &str, languages: &[String]) -> Self {
        Self {
            name: name.to_string(),
            ok: true,
            detail: languages.join(", "),
        }
    }

    fn failed(name: &str, detail: impl Into<String>) -> Self {
        Self {
            name: name.to_string(),
            ok: false,
            detail: detail.into(),
        }
    }
}

fn load_ignore(root: &Path) -> Result<Gitignore> {
    let mut builder = GitignoreBuilder::new(root);
    let gi = root.join(".gitignore");
    if gi.is_file() {
        let _ = builder.add(&gi);
    }
    // Always ignore .git
    let _ = builder.add_line(None, ".git/");
    builder
        .build()
        .map_err(|e| WorkspaceError::Io(io::Error::other(e.to_string())))
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn open_write_search_version() {
        let dir = tempdir().unwrap();
        let ws = Workspace::open(dir.path()).unwrap();
        ws.write_file("src/main.rs", "fn main() {\n    println!(\"hi\");\n}\n")
            .unwrap();
        assert_eq!(ws.document_version("src/main.rs").unwrap(), 1);
        let hits = ws
            .search(SearchOptions {
                query: "println".into(),
                ..Default::default()
            })
            .unwrap();
        assert_eq!(hits.len(), 1);
        let syms = ws.file_symbols("src/main.rs").unwrap();
        assert!(syms.iter().any(|s| s.name == "main"));
    }

    #[test]
    fn version_conflict() {
        let dir = tempdir().unwrap();
        let ws = Workspace::open(dir.path()).unwrap();
        ws.write_file("a.txt", "one").unwrap();
        let r = ws.execute_tool(WorkspaceToolRequest::WriteFile {
            path: "a.txt".into(),
            content: "two".into(),
            expected_version: Some(99),
        });
        assert!(matches!(r, Err(WorkspaceError::VersionConflict { .. })));
    }

    #[test]
    fn incremental_rename() {
        let dir = tempdir().unwrap();
        let ws = Workspace::open(dir.path()).unwrap();
        ws.write_file("old.rs", "fn legacy() {}").unwrap();
        ws.rename("old.rs", "new.rs").unwrap();
        assert!(ws.file_metadata("old.rs").unwrap().is_none());
        assert!(ws.file_metadata("new.rs").unwrap().is_some());
    }

    #[test]
    fn language_servers_report_missing_or_bad_config_and_bad_commands() {
        let dir = tempdir().unwrap();
        let ws = Workspace::open(dir.path()).unwrap();
        // Yapılandırma yok
        let r = ws.start_language_servers();
        assert_eq!(r.len(), 1);
        assert!(!r[0].ok);
        // Bozuk yapılandırma
        fs::create_dir_all(dir.path().join(".yoza")).unwrap();
        fs::write(dir.path().join(LSP_CONFIG_PATH), "{").unwrap();
        let r = ws.start_language_servers();
        assert!(!r[0].ok && r[0].detail.contains("okunamadı"));
        // Olmayan komut: başarısız rapor, kayıt yok
        fs::write(
            dir.path().join(LSP_CONFIG_PATH),
            r#"{"servers":[{"name":"yok","command":"yoza-no-such-server-xyz","languages":["rust"]}]}"#,
        )
        .unwrap();
        let r = ws.start_language_servers();
        assert_eq!(r.len(), 1);
        assert!(!r[0].ok);
        assert_eq!(r[0].name, "yok");
        assert_eq!(ws.language_server_count(), 0);
    }

    /// Sahte bir LSP sunucusuyla uçtan uca: başlat → didOpen → publishDiagnostics
    /// → Problems'te görünür → durdur. `python3` yoksa atlanır.
    #[test]
    fn language_server_diagnostics_reach_problems() {
        if std::process::Command::new("python3")
            .arg("--version")
            .output()
            .is_err()
        {
            return;
        }
        const MOCK: &str = r#"
import sys, json
def read():
    n = None
    while True:
        line = sys.stdin.buffer.readline()
        if not line:
            return None
        line = line.decode().strip()
        if line == "":
            break
        if line.lower().startswith("content-length:"):
            n = int(line.split(":")[1])
    if n is None:
        return None
    return json.loads(sys.stdin.buffer.read(n))
def send(m):
    b = json.dumps(m).encode()
    sys.stdout.buffer.write(b"Content-Length: %d\r\n\r\n" % len(b) + b)
    sys.stdout.buffer.flush()
while True:
    m = read()
    if m is None:
        break
    meth = m.get("method")
    if meth == "initialize":
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"capabilities": {}}})
        send({"jsonrpc": "2.0", "id": 99, "method": "window/workDoneProgress/create", "params": {}})
    elif meth == "textDocument/didOpen":
        send({"jsonrpc": "2.0", "method": "textDocument/publishDiagnostics", "params": {
            "uri": m["params"]["textDocument"]["uri"],
            "diagnostics": [{"range": {"start": {"line": 0, "character": 0},
                                       "end": {"line": 0, "character": 2}},
                             "severity": 2, "source": "mock", "message": "mock sorun"}]}})
    elif meth == "textDocument/hover":
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"contents": {"kind": "markdown", "value": "mock hover"}}})
    elif meth == "textDocument/definition":
        u = m["params"]["textDocument"]["uri"].rsplit("/", 1)[0] + "/b.rs"
        send({"jsonrpc": "2.0", "id": m["id"], "result": [{"uri": u, "range": {"start": {"line": 2, "character": 3}, "end": {"line": 2, "character": 5}}}]})
    elif meth == "textDocument/completion":
        send({"jsonrpc": "2.0", "id": m["id"], "result": {"items": [{"label": "mock_item", "detail": "d"}]}})
    elif meth == "shutdown":
        send({"jsonrpc": "2.0", "id": m["id"], "result": None})
    elif meth == "exit":
        break
"#;
        let dir = tempdir().unwrap();
        let ws = Workspace::open(dir.path()).unwrap();
        let script = dir.path().join("mock_lsp.py");
        fs::write(&script, MOCK).unwrap();
        fs::create_dir_all(dir.path().join(".yoza")).unwrap();
        let cfg = serde_json::json!({"servers": [{
            "name": "mock", "command": "python3",
            "args": [script.to_string_lossy()], "languages": ["rust"]
        }]});
        fs::write(dir.path().join(LSP_CONFIG_PATH), cfg.to_string()).unwrap();
        let reports = ws.start_language_servers();
        assert!(reports[0].ok, "{reports:?}");
        assert_eq!(ws.language_server_count(), 1);

        ws.write_file("a.rs", "fn a() {}\n").unwrap();
        let mut found = false;
        for _ in 0..60 {
            let p = ws.problems_for("a.rs").unwrap();
            if p.iter().any(|d| d.message == "mock sorun") {
                found = true;
                break;
            }
            std::thread::sleep(std::time::Duration::from_millis(50));
        }
        assert!(found, "sunucu tanısı Problems'e ulaşmadı");

        // Faz 5d: hover / tanım / tamamlama (kaydedilmemiş metinle).
        let hover = ws.lsp_hover("a.rs", "fn a() {}\n", 0, 3).unwrap();
        assert_eq!(hover.as_deref(), Some("mock hover"));
        let defs = ws.lsp_definition("a.rs", "fn a() {}\n", 0, 3).unwrap();
        assert_eq!(defs.len(), 1);
        assert_eq!(defs[0].0, "b.rs");
        assert_eq!(defs[0].1.start_line, 3, "1 tabanlı");
        assert_eq!(defs[0].1.start_column, 4);
        let comp = ws.lsp_completion("a.rs", "fn a() {}\n", 0, 3).unwrap();
        assert_eq!(comp[0].label, "mock_item");
        // Sunucusu olmayan dilde sessizce boş.
        ws.write_file("x.py", "x = 1\n").unwrap();
        assert!(ws.lsp_hover("x.py", "x = 1\n", 0, 0).unwrap().is_none());
        assert!(ws
            .lsp_definition("x.py", "x = 1\n", 0, 0)
            .unwrap()
            .is_empty());
        // Kök dışı yol hata.
        assert!(ws.lsp_hover("../x.rs", "", 0, 0).is_err());

        ws.stop_language_servers();
        assert_eq!(ws.language_server_count(), 0);
        assert!(ws.problems_for("a.rs").unwrap().is_empty());
    }

    #[test]
    fn problems_for_reports_syntax_errors_without_a_language_server() {
        let dir = tempdir().unwrap();
        let ws = Workspace::open(dir.path()).unwrap();
        ws.write_file("ok.rs", "fn main() {}\n").unwrap();
        ws.write_file("bad.rs", "fn main() {\n").unwrap();
        ws.write_file("bad.json", "{\"a\": 1,}").unwrap();
        ws.write_file("notes.txt", "(((").unwrap();
        assert!(ws.problems_for("ok.rs").unwrap().is_empty());
        let bad = ws.problems_for("bad.rs").unwrap();
        assert_eq!(bad.len(), 1);
        assert_eq!(bad[0].severity, DiagnosticSeverity::Error);
        assert_eq!(bad[0].path, "bad.rs");
        assert_eq!(ws.problems_for("bad.json").unwrap().len(), 1);
        assert!(ws.problems_for("notes.txt").unwrap().is_empty());
        // Kök dışı yol hata olarak yayılır.
        assert!(ws.problems_for("../x.rs").is_err());
        // Agent aracı da aynı tanıları görür.
        let r = ws
            .execute_tool(WorkspaceToolRequest::GetDiagnostics {
                path: Some("bad.rs".into()),
            })
            .unwrap();
        match r {
            WorkspaceToolResponse::Diagnostics { diagnostics } => {
                assert_eq!(diagnostics.len(), 1)
            }
            other => panic!("beklenmeyen yanıt: {other:?}"),
        }
    }
}
