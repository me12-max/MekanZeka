// ============================================================
// agents/tools/git_builtin.rs
//
// `git` komutunun SÜREÇSİZ karşılığı (mekanzeka-terminal BuiltinCommand).
//
// iOS'ta `fork/exec` yok; Android mağaza sürümünde `git` ikilisi yok.
// Bu işleyici, `mekanzeka_workspace::GitBackend` (gömülü libgit2 veya CLI)
// üzerinden `status | log | diff | add | reset | commit` komutlarını sunar.
//
// Güvenlik: çağrı zaten `TerminalAgentTool` içinde CommandPolicy (allow/ask/
// deny) ve yol hapsinden geçmiştir; arka uç ayrıca yolları kendi içinde
// doğrular (`..`/mutlak yol reddedilir, desenler genişletilmez).
// ============================================================

use std::path::Path;
use std::sync::Arc;

use mekanzeka_terminal::{BuiltinCommand, BuiltinOutcome, TerminalError};
use mekanzeka_workspace::{GitBackend, GitStatusKind, WorkspaceError};

pub struct GitBuiltin {
    backend: Arc<dyn GitBackend>,
    /// Süreçsiz (embedded) kipte `git` programını ASLA başlatma: arka uç CLI ise
    /// (derlemede `embedded-git` özelliği yoksa) açık bir hata ver.
    forbid_spawn: bool,
}

impl GitBuiltin {
    pub fn new(backend: Arc<dyn GitBackend>) -> Self {
        Self {
            backend,
            forbid_spawn: false,
        }
    }

    /// Platforma uygun arka uç (bkz. `mekanzeka_workspace::default_backend`).
    pub fn platform() -> Self {
        Self::new(mekanzeka_workspace::default_backend())
    }

    /// Süreç başlatmanın yasak olduğu kip için (iOS / Android mağaza).
    pub fn without_spawning(mut self) -> Self {
        self.forbid_spawn = true;
        self
    }
}

#[async_trait::async_trait]
impl BuiltinCommand for GitBuiltin {
    fn name(&self) -> &str {
        "git"
    }

    fn summary(&self) -> &str {
        "git init | status | log [-n N] | diff [--staged] [yol] | add <yol|.> | reset <yol> | commit -m <mesaj>"
    }

    async fn run(
        &self,
        args: &[String],
        cwd: Option<&Path>,
    ) -> Result<BuiltinOutcome, TerminalError> {
        let Some(root) = cwd.map(Path::to_path_buf) else {
            return Ok(BuiltinOutcome::fail(1, "çalışma dizini tanımlı değil\n"));
        };
        if self.forbid_spawn && self.backend.capabilities().spawns_process {
            return Ok(BuiltinOutcome::fail(
                1,
                "git: gömülü git motoru bu derlemede yok (`embedded-git` özelliği kapalı); \
                 bu ortamda `git` programı başlatılmaz.\n",
            ));
        }
        let backend = self.backend.clone();
        let args = args.to_vec();
        tokio::task::spawn_blocking(move || run_git(backend.as_ref(), &root, &args))
            .await
            .map_err(|e| TerminalError::Io(std::io::Error::other(e)))
    }
}

const USAGE: &str = "kullanım:\n  git init\n  git status\n  git log [-n N]\n  git diff [--staged] [yol]\n  git add <yol|.>\n  git reset <yol>\n  git commit -m <mesaj>\n";

fn err(e: WorkspaceError) -> BuiltinOutcome {
    match e {
        WorkspaceError::NotGitRepository => BuiltinOutcome::fail(128, "fatal: git deposu değil\n"),
        other => BuiltinOutcome::fail(1, format!("hata: {other}\n")),
    }
}

fn code_letter(kind: GitStatusKind) -> char {
    match kind {
        GitStatusKind::Added => 'A',
        GitStatusKind::Modified => 'M',
        GitStatusKind::Deleted => 'D',
        GitStatusKind::Renamed => 'R',
        GitStatusKind::Untracked => '?',
        GitStatusKind::Conflicted => 'U',
        GitStatusKind::TypeChanged => 'T',
        GitStatusKind::Ignored => '!',
        GitStatusKind::Unknown => ' ',
    }
}

pub(crate) fn run_git(backend: &dyn GitBackend, root: &Path, args: &[String]) -> BuiltinOutcome {
    let Some((sub, rest)) = args.split_first() else {
        return BuiltinOutcome::fail(1, USAGE);
    };
    match sub.as_str() {
        "init" => init(backend, root),
        "status" => status(backend, root),
        "log" => log(backend, root, rest),
        "diff" => diff(backend, root, rest),
        "add" => add(backend, root, rest),
        "reset" => reset(backend, root, rest),
        "commit" => commit(backend, root, rest),
        "help" | "--help" | "-h" => BuiltinOutcome::ok(USAGE),
        other => BuiltinOutcome::fail(
            1,
            format!("git: '{other}' bu ortamda desteklenmiyor.\n{USAGE}"),
        ),
    }
}

fn init(backend: &dyn GitBackend, root: &Path) -> BuiltinOutcome {
    match backend.init(root) {
        Ok(()) => BuiltinOutcome::ok("git deposu başlatıldı\n"),
        Err(e) => err(e),
    }
}

fn status(backend: &dyn GitBackend, root: &Path) -> BuiltinOutcome {
    let st = match backend.status(root) {
        Ok(s) => s,
        Err(e) => return err(e),
    };
    let mut out = String::new();
    let mut head = format!("## {}", st.branch.as_deref().unwrap_or("(detached)"));
    if st.ahead > 0 || st.behind > 0 {
        head.push_str(&format!(" [önde {}, geride {}]", st.ahead, st.behind));
    }
    out.push_str(&head);
    out.push('\n');
    for e in &st.entries {
        let l = code_letter(e.kind);
        let code = if e.kind == GitStatusKind::Untracked {
            "??".to_string()
        } else if e.staged && e.worktree {
            format!("{l}{l}")
        } else if e.staged {
            format!("{l} ")
        } else {
            format!(" {l}")
        };
        out.push_str(&format!("{code} {}\n", e.path));
    }
    BuiltinOutcome::ok(out)
}

fn log(backend: &dyn GitBackend, root: &Path, rest: &[String]) -> BuiltinOutcome {
    let mut max = 10u32;
    let mut it = rest.iter();
    while let Some(a) = it.next() {
        if a == "-n" {
            match it.next().and_then(|v| v.parse().ok()) {
                Some(n) => max = n,
                None => return BuiltinOutcome::fail(1, "git log: -n için sayı gerekli\n"),
            }
        } else if let Some(n) = a.strip_prefix('-').and_then(|v| v.parse().ok()) {
            max = n;
        } else {
            return BuiltinOutcome::fail(1, format!("git log: bilinmeyen seçenek '{a}'\n"));
        }
    }
    match backend.log(root, max, None) {
        Ok(commits) => BuiltinOutcome::ok(
            commits
                .iter()
                .map(|c| format!("{} {} ({})\n", c.short_hash, c.subject, c.author))
                .collect::<String>(),
        ),
        Err(e) => err(e),
    }
}

fn diff(backend: &dyn GitBackend, root: &Path, rest: &[String]) -> BuiltinOutcome {
    let mut staged = false;
    let mut path: Option<&str> = None;
    for a in rest {
        match a.as_str() {
            "--staged" | "--cached" => staged = true,
            "--" => {}
            p if !p.starts_with('-') && path.is_none() => path = Some(p),
            other => {
                return BuiltinOutcome::fail(1, format!("git diff: desteklenmeyen '{other}'\n"));
            }
        }
    }
    match backend.diff(root, staged, path) {
        Ok(d) => {
            let mut out = String::new();
            for f in &d.files {
                out.push_str(&format!("--- {} ({})\n", f.path, f.status));
                for h in &f.hunks {
                    out.push_str(&h.header);
                    out.push('\n');
                    for l in &h.lines {
                        out.push_str(l);
                        out.push('\n');
                    }
                }
            }
            BuiltinOutcome::ok(out)
        }
        Err(e) => err(e),
    }
}

fn add(backend: &dyn GitBackend, root: &Path, rest: &[String]) -> BuiltinOutcome {
    if rest.is_empty() {
        return BuiltinOutcome::fail(1, "git add: yol belirtilmedi\n");
    }
    for p in rest {
        let result = if p == "." || p == "-A" || p == "--all" {
            // Tüm değişiklikler: durumdaki her yolu tek tek sahneye al.
            backend.status(root).and_then(|st| {
                st.entries
                    .iter()
                    .filter(|e| e.worktree || e.kind == GitStatusKind::Untracked)
                    .try_for_each(|e| backend.stage(root, &e.path))
            })
        } else {
            backend.stage(root, p)
        };
        if let Err(e) = result {
            return err(e);
        }
    }
    BuiltinOutcome::ok("")
}

fn reset(backend: &dyn GitBackend, root: &Path, rest: &[String]) -> BuiltinOutcome {
    let paths: Vec<&String> = rest.iter().filter(|a| a.as_str() != "--").collect();
    if paths.is_empty() {
        return BuiltinOutcome::fail(1, "git reset: yol belirtilmedi\n");
    }
    for p in paths {
        if let Err(e) = backend.unstage(root, p) {
            return err(e);
        }
    }
    BuiltinOutcome::ok("")
}

fn commit(backend: &dyn GitBackend, root: &Path, rest: &[String]) -> BuiltinOutcome {
    let Some(pos) = rest.iter().position(|a| a == "-m") else {
        return BuiltinOutcome::fail(1, "git commit: -m <mesaj> gerekli\n");
    };
    let message = rest[pos + 1..].join(" ");
    match backend.commit(root, &message) {
        Ok(()) => BuiltinOutcome::ok("commit oluşturuldu\n"),
        Err(e) => err(e),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn a(s: &[&str]) -> Vec<String> {
        s.iter().map(|x| x.to_string()).collect()
    }

    /// `git` programına bağlı olmayan, durumsuz bir sahte arka uç.
    struct NoRepo;
    macro_rules! nope {
        () => {
            Err(WorkspaceError::NotGitRepository)
        };
    }
    impl GitBackend for NoRepo {
        fn name(&self) -> &'static str {
            "yok"
        }
        fn capabilities(&self) -> mekanzeka_workspace::GitCapabilities {
            mekanzeka_workspace::GitCapabilities {
                spawns_process: false,
                worktrees: false,
            }
        }
        fn status(&self, _: &Path) -> mekanzeka_workspace::Result<mekanzeka_workspace::GitStatus> {
            nope!()
        }
        fn diff(
            &self,
            _: &Path,
            _: bool,
            _: Option<&str>,
        ) -> mekanzeka_workspace::Result<mekanzeka_workspace::GitDiff> {
            nope!()
        }
        fn stage(&self, _: &Path, _: &str) -> mekanzeka_workspace::Result<()> {
            nope!()
        }
        fn unstage(&self, _: &Path, _: &str) -> mekanzeka_workspace::Result<()> {
            nope!()
        }
        fn commit(&self, _: &Path, _: &str) -> mekanzeka_workspace::Result<()> {
            nope!()
        }
        fn log(
            &self,
            _: &Path,
            _: u32,
            _: Option<&str>,
        ) -> mekanzeka_workspace::Result<Vec<mekanzeka_workspace::GitCommit>> {
            nope!()
        }
        fn blame(
            &self,
            _: &Path,
            _: &str,
            _: Option<u32>,
            _: Option<u32>,
        ) -> mekanzeka_workspace::Result<Vec<mekanzeka_workspace::GitBlameLine>> {
            nope!()
        }
        fn worktree_list(
            &self,
            _: &Path,
        ) -> mekanzeka_workspace::Result<Vec<mekanzeka_workspace::GitWorktree>> {
            nope!()
        }
        fn worktree_add(
            &self,
            _: &Path,
            _: &Path,
            _: Option<&str>,
            _: bool,
        ) -> mekanzeka_workspace::Result<mekanzeka_workspace::GitWorktree> {
            nope!()
        }
        fn worktree_remove(&self, _: &Path, _: &Path, _: bool) -> mekanzeka_workspace::Result<()> {
            nope!()
        }
    }

    #[test]
    fn init_reports_backend_errors() {
        // Varsayılan `init` (desteklemeyen arka uç) açık bir hata döner.
        let r = run_git(&NoRepo, Path::new("."), &a(&["init"]));
        assert_eq!(r.code, 1);
        assert!(String::from_utf8_lossy(&r.stderr).contains("init"));
    }

    #[test]
    fn usage_and_unknown_subcommands() {
        let b = NoRepo;
        let r = run_git(&b, Path::new("."), &[]);
        assert_eq!(r.code, 1);
        let r = run_git(&b, Path::new("."), &a(&["push"]));
        assert_eq!(r.code, 1);
        assert!(String::from_utf8_lossy(&r.stderr).contains("desteklenmiyor"));
        assert_eq!(run_git(&b, Path::new("."), &a(&["help"])).code, 0);
    }

    #[test]
    fn not_a_repo_maps_to_fatal_128() {
        let b = NoRepo;
        for cmd in [
            &["status"][..],
            &["log"],
            &["diff"],
            &["add", "x"],
            &["commit", "-m", "m"],
        ] {
            let r = run_git(&b, Path::new("."), &a(cmd));
            assert_eq!(r.code, 128, "{cmd:?}");
        }
    }

    #[test]
    fn argument_validation() {
        let b = NoRepo;
        assert_eq!(run_git(&b, Path::new("."), &a(&["commit"])).code, 1);
        assert_eq!(run_git(&b, Path::new("."), &a(&["add"])).code, 1);
        assert_eq!(run_git(&b, Path::new("."), &a(&["reset"])).code, 1);
        assert_eq!(run_git(&b, Path::new("."), &a(&["log", "-n", "x"])).code, 1);
        assert_eq!(
            run_git(&b, Path::new("."), &a(&["diff", "--bilinmeyen"])).code,
            1
        );
    }

    #[tokio::test]
    async fn embedded_mode_never_spawns_cli_git() {
        let git = GitBuiltin::new(Arc::new(mekanzeka_workspace::CliGit)).without_spawning();
        let r = git
            .run(&a(&["status"]), Some(Path::new(".")))
            .await
            .unwrap();
        assert_eq!(r.code, 1);
        assert!(String::from_utf8_lossy(&r.stderr).contains("embedded-git"));
    }
}
