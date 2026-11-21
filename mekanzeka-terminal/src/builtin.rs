//! Uygulama içi (süreç başlatmayan) komut yorumlayıcısı.
//!
//! iOS'ta `fork/exec` yoktur; Android'de (Play) uygulama verisinden ikili
//! çalıştırmak engellidir. Bu arka uç, komutları süreç yerine Rust içinde
//! çalışan [`BuiltinCommand`] işleyicilerine yönlendirir. Ana bilgisayar
//! (ör. `git`, `wasm`, `agent` komutları) kendi işleyicilerini kaydeder.
//!
//! Dosya komutları (`ls`, `cat`) çalışma dizinine hapsedilir.

use std::collections::BTreeMap;
use std::path::{Component, Path, PathBuf};
use std::sync::Arc;
use std::time::Instant;

use crate::{
    CommandSpec, ExecutionBackend, ExitStatus, ProcessOutput, ProcessResult, TerminalCapabilities,
    TerminalError,
};

/// Structured description of a registered builtin (agent / UI catalog entry).
///
/// Prefer this over parsing `help` text. Hosts register handlers; agents query
/// [`BuiltinBackend::catalog`] or [`crate::TerminalSurface`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BuiltinInfo {
    pub name: String,
    pub summary: String,
}

/// Bir yerleşik komutun sonucu.
#[derive(Debug, Clone, Default)]
pub struct BuiltinOutcome {
    pub code: i32,
    pub stdout: Vec<u8>,
    pub stderr: Vec<u8>,
}

impl BuiltinOutcome {
    pub fn ok(text: impl Into<String>) -> Self {
        Self {
            code: 0,
            stdout: text.into().into_bytes(),
            stderr: Vec::new(),
        }
    }

    pub fn fail(code: i32, message: impl Into<String>) -> Self {
        Self {
            code,
            stdout: Vec::new(),
            stderr: message.into().into_bytes(),
        }
    }
}

/// Yerleşik komut işleyicisi.
#[allow(clippy::double_must_use)]
#[async_trait::async_trait]
pub trait BuiltinCommand: Send + Sync {
    fn name(&self) -> &str;
    fn summary(&self) -> &str;
    async fn run(
        &self,
        args: &[String],
        cwd: Option<&Path>,
    ) -> Result<BuiltinOutcome, TerminalError>;
}

/// Komut kayıt defteri + yürütücü. Süreç başlatmaz.
#[derive(Clone)]
pub struct BuiltinBackend {
    commands: BTreeMap<String, Arc<dyn BuiltinCommand>>,
}

impl Default for BuiltinBackend {
    fn default() -> Self {
        Self::new()
    }
}

impl BuiltinBackend {
    /// `echo`, `pwd`, `ls`, `cat` ve `help` ile gelir.
    pub fn new() -> Self {
        let mut b = Self::empty();
        b.register(Arc::new(Echo));
        b.register(Arc::new(Pwd));
        b.register(Arc::new(Ls));
        b.register(Arc::new(Cat));
        b
    }

    pub fn empty() -> Self {
        Self {
            commands: BTreeMap::new(),
        }
    }

    /// Komutu kaydet (aynı ad varsa değiştirir).
    pub fn register(&mut self, command: Arc<dyn BuiltinCommand>) {
        self.commands.insert(command.name().to_string(), command);
    }

    pub fn names(&self) -> Vec<String> {
        let mut v: Vec<String> = self.commands.keys().cloned().collect();
        v.push("help".into());
        v.sort();
        v
    }

    /// Machine-readable catalog for agents and UI (includes synthetic `help`).
    pub fn catalog(&self) -> Vec<BuiltinInfo> {
        let mut entries: Vec<BuiltinInfo> = self
            .commands
            .values()
            .map(|c| BuiltinInfo {
                name: c.name().to_string(),
                summary: c.summary().to_string(),
            })
            .collect();
        entries.push(BuiltinInfo {
            name: "help".into(),
            summary: "bu listeyi göster".into(),
        });
        entries.sort_by(|a, b| a.name.cmp(&b.name));
        entries
    }

    fn help_text(&self) -> String {
        let mut out = String::from("Yerleşik komutlar:\n");
        for c in self.commands.values() {
            out.push_str(&format!("  {:<8} {}\n", c.name(), c.summary()));
        }
        out.push_str("  help     bu listeyi göster\n");
        out
    }
}

fn enforce(
    outcome: BuiltinOutcome,
    spec: &CommandSpec,
    started: Instant,
) -> Result<ProcessResult, TerminalError> {
    if outcome.stdout.len() > spec.limits.max_stdout_bytes {
        return Err(TerminalError::OutputLimitExceeded(
            spec.limits.max_stdout_bytes,
        ));
    }
    if outcome.stderr.len() > spec.limits.max_stderr_bytes {
        return Err(TerminalError::OutputLimitExceeded(
            spec.limits.max_stderr_bytes,
        ));
    }
    Ok(ProcessResult {
        status: ExitStatus::from_code(outcome.code),
        output: ProcessOutput {
            stdout: outcome.stdout,
            stderr: outcome.stderr,
        },
        duration: started.elapsed(),
    })
}

#[async_trait::async_trait]
impl ExecutionBackend for BuiltinBackend {
    fn capabilities(&self) -> TerminalCapabilities {
        TerminalCapabilities::CONSTRAINED
    }

    fn builtin_catalog(&self) -> Vec<BuiltinInfo> {
        self.catalog()
    }

    async fn execute(&self, spec: CommandSpec) -> Result<ProcessResult, TerminalError> {
        spec.validate()?;
        let started = Instant::now();

        let outcome = if spec.program == "help" {
            BuiltinOutcome::ok(self.help_text())
        } else if let Some(cmd) = self.commands.get(&spec.program) {
            let run = cmd.run(&spec.args, spec.cwd.as_deref());
            match spec.limits.timeout {
                Some(t) => tokio::time::timeout(t, run)
                    .await
                    .map_err(|_| TerminalError::Timeout(t))??,
                None => run.await?,
            }
        } else {
            BuiltinOutcome::fail(
                127,
                format!(
                    "komut bulunamadı: {} (bu ortamda yalnızca yerleşik komutlar var; `help` yaz)\n",
                    spec.program
                ),
            )
        };
        enforce(outcome, &spec, started)
    }
}

// ── Yol hapsi ────────────────────────────────────────────────

/// `arg`'ı `cwd` içinde çöz; dışarı çıkıyorsa `None`.
fn confine(cwd: &Path, arg: &str) -> Option<PathBuf> {
    let p = Path::new(arg);
    if p.is_absolute()
        || p.components()
            .any(|c| matches!(c, Component::ParentDir | Component::Prefix(_)))
    {
        return None;
    }
    let root = cwd.canonicalize().ok()?;
    let full = root.join(p).canonicalize().ok()?;
    full.starts_with(&root).then_some(full)
}

fn need_cwd() -> BuiltinOutcome {
    BuiltinOutcome::fail(1, "çalışma dizini tanımlı değil\n")
}

struct Echo;

#[async_trait::async_trait]
impl BuiltinCommand for Echo {
    fn name(&self) -> &str {
        "echo"
    }
    fn summary(&self) -> &str {
        "argümanları yazdır"
    }
    async fn run(
        &self,
        args: &[String],
        _: Option<&Path>,
    ) -> Result<BuiltinOutcome, TerminalError> {
        Ok(BuiltinOutcome::ok(format!("{}\n", args.join(" "))))
    }
}

struct Pwd;

#[async_trait::async_trait]
impl BuiltinCommand for Pwd {
    fn name(&self) -> &str {
        "pwd"
    }
    fn summary(&self) -> &str {
        "çalışma dizinini yazdır"
    }
    async fn run(&self, _: &[String], cwd: Option<&Path>) -> Result<BuiltinOutcome, TerminalError> {
        Ok(match cwd {
            Some(c) => BuiltinOutcome::ok(format!("{}\n", c.display())),
            None => need_cwd(),
        })
    }
}

struct Ls;

#[async_trait::async_trait]
impl BuiltinCommand for Ls {
    fn name(&self) -> &str {
        "ls"
    }
    fn summary(&self) -> &str {
        "dizin içeriğini listele (çalışma dizini içinde)"
    }
    async fn run(
        &self,
        args: &[String],
        cwd: Option<&Path>,
    ) -> Result<BuiltinOutcome, TerminalError> {
        let Some(cwd) = cwd.map(Path::to_path_buf) else {
            return Ok(need_cwd());
        };
        let target = args.first().cloned().unwrap_or_else(|| ".".into());
        tokio::task::spawn_blocking(move || {
            let Some(dir) = confine(&cwd, &target) else {
                return Ok(BuiltinOutcome::fail(
                    1,
                    "yol çalışma dizininin dışında veya bulunamadı\n",
                ));
            };
            let mut names = Vec::new();
            for entry in std::fs::read_dir(&dir).map_err(TerminalError::Io)? {
                let entry = entry.map_err(TerminalError::Io)?;
                let mut name = entry.file_name().to_string_lossy().into_owned();
                if entry.file_type().map(|t| t.is_dir()).unwrap_or(false) {
                    name.push('/');
                }
                names.push(name);
            }
            names.sort();
            Ok(BuiltinOutcome::ok(
                names.iter().map(|n| format!("{n}\n")).collect::<String>(),
            ))
        })
        .await
        .map_err(|e| TerminalError::Io(std::io::Error::other(e)))?
    }
}

struct Cat;

#[async_trait::async_trait]
impl BuiltinCommand for Cat {
    fn name(&self) -> &str {
        "cat"
    }
    fn summary(&self) -> &str {
        "dosya içeriğini yazdır (çalışma dizini içinde)"
    }
    async fn run(
        &self,
        args: &[String],
        cwd: Option<&Path>,
    ) -> Result<BuiltinOutcome, TerminalError> {
        let Some(cwd) = cwd.map(Path::to_path_buf) else {
            return Ok(need_cwd());
        };
        let Some(target) = args.first().cloned() else {
            return Ok(BuiltinOutcome::fail(1, "kullanım: cat <dosya>\n"));
        };
        tokio::task::spawn_blocking(move || {
            let Some(file) = confine(&cwd, &target) else {
                return Ok(BuiltinOutcome::fail(
                    1,
                    "yol çalışma dizininin dışında veya bulunamadı\n",
                ));
            };
            if !file.is_file() {
                return Ok(BuiltinOutcome::fail(1, "bu bir dosya değil\n"));
            }
            Ok(BuiltinOutcome {
                code: 0,
                stdout: std::fs::read(&file).map_err(TerminalError::Io)?,
                stderr: Vec::new(),
            })
        })
        .await
        .map_err(|e| TerminalError::Io(std::io::Error::other(e)))?
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{CommandBuilder, ExecutionLimits};

    fn spec(program: &str, args: &[&str], cwd: Option<&Path>) -> CommandSpec {
        let mut b = CommandBuilder::new(program)
            .unwrap()
            .args(args.iter().copied());
        if let Some(c) = cwd {
            b = b.cwd(c);
        }
        b.build()
    }

    fn temp() -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "mekanzeka-term-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        std::fs::create_dir_all(&d).unwrap();
        d
    }

    #[tokio::test]
    async fn echo_and_help_work_without_spawning() {
        let b = BuiltinBackend::new();
        assert!(!b.capabilities().spawns_process);
        assert!(!b.capabilities().pty);
        let r = b.execute(spec("echo", &["a", "b"], None)).await.unwrap();
        assert_eq!(r.output.stdout_string(), "a b\n");
        let h = b.execute(spec("help", &[], None)).await.unwrap();
        assert!(h.output.stdout_string().contains("ls"));
    }

    #[tokio::test]
    async fn unknown_command_exits_127_and_never_spawns() {
        let b = BuiltinBackend::new();
        // `sh` gerçek bir program olsa da yerleşik değildir → çalıştırılmaz.
        let r = b
            .execute(spec("sh", &["-c", "echo pwned"], None))
            .await
            .unwrap();
        assert_eq!(r.status.code(), Some(127));
        assert!(!r.status.success());
        assert!(r.output.stdout.is_empty());
    }

    #[tokio::test]
    async fn ls_and_cat_are_confined_to_cwd() {
        let dir = temp();
        std::fs::write(dir.join("a.txt"), "merhaba").unwrap();
        std::fs::create_dir(dir.join("alt")).unwrap();
        let b = BuiltinBackend::new();

        let ls = b.execute(spec("ls", &[], Some(&dir))).await.unwrap();
        assert_eq!(ls.output.stdout_string(), "a.txt\nalt/\n");

        let cat = b
            .execute(spec("cat", &["a.txt"], Some(&dir)))
            .await
            .unwrap();
        assert_eq!(cat.output.stdout_string(), "merhaba");

        for bad in ["../x", "/etc/passwd", "alt/../../x"] {
            let r = b.execute(spec("cat", &[bad], Some(&dir))).await.unwrap();
            assert!(!r.status.success(), "{bad}");
        }
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn symlink_escape_is_blocked() {
        let dir = temp();
        let outside = temp();
        std::fs::write(outside.join("secret.txt"), "gizli").unwrap();
        std::os::unix::fs::symlink(&outside, dir.join("link")).unwrap();
        let b = BuiltinBackend::new();
        let r = b
            .execute(spec("cat", &["link/secret.txt"], Some(&dir)))
            .await
            .unwrap();
        assert!(!r.status.success());
        assert!(r.output.stdout.is_empty());
        let _ = std::fs::remove_dir_all(&dir);
        let _ = std::fs::remove_dir_all(&outside);
    }

    #[tokio::test]
    async fn output_limit_is_enforced() {
        let dir = temp();
        std::fs::write(dir.join("big.txt"), vec![b'x'; 100]).unwrap();
        let b = BuiltinBackend::new();
        let s = CommandBuilder::new("cat")
            .unwrap()
            .arg("big.txt")
            .cwd(&dir)
            .limits(ExecutionLimits::default().max_output(10, 10))
            .build();
        assert!(matches!(
            b.execute(s).await,
            Err(TerminalError::OutputLimitExceeded(10))
        ));
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[tokio::test]
    async fn host_can_register_custom_command() {
        struct Hello;
        #[async_trait::async_trait]
        impl BuiltinCommand for Hello {
            fn name(&self) -> &str {
                "hello"
            }
            fn summary(&self) -> &str {
                "selam"
            }
            async fn run(
                &self,
                _: &[String],
                _: Option<&Path>,
            ) -> Result<BuiltinOutcome, TerminalError> {
                Ok(BuiltinOutcome::ok("selam\n"))
            }
        }
        let mut b = BuiltinBackend::new();
        b.register(Arc::new(Hello));
        assert!(b.names().contains(&"hello".to_string()));
        let r = b.execute(spec("hello", &[], None)).await.unwrap();
        assert_eq!(r.output.stdout_string(), "selam\n");
    }
}
