//! Adaptive execution backend that selects process or constrained (mobile) mode.

use crate::{
    BuiltinBackend, CommandSpec, ExecutionBackend, LocalProcessBackend, ProcessResult,
    TerminalCapabilities, TerminalError,
};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ExecutionMode {
    /// Real processes + PTY (desktop, Termux, server).
    Process,
    /// Constrained mobile mode: no process/PTY, allowlisted builtins only
    /// (`git`, `ls`, `echo`, … via [`BuiltinBackend`]).
    Embedded,
}

impl ExecutionMode {
    /// Runtime decision. Priority: `MEKANZEKA_TERMINAL_MODE=process|embedded`,
    /// then platform: iOS → Embedded; Android → Process only inside Termux,
    /// otherwise Embedded; everything else → Process.
    pub fn detect() -> Self {
        Self::decide(
            std::env::var("MEKANZEKA_TERMINAL_MODE").ok().as_deref(),
            cfg!(target_os = "ios"),
            cfg!(target_os = "android"),
            std::env::var_os("TERMUX_VERSION").is_some()
                || std::env::var("PREFIX")
                    .map(|p| p.starts_with("/data/data/com.termux"))
                    .unwrap_or(false),
        )
    }

    pub(crate) fn decide(forced: Option<&str>, ios: bool, android: bool, termux: bool) -> Self {
        match forced {
            Some("process") => return Self::Process,
            Some("embedded") => return Self::Embedded,
            _ => {}
        }
        if ios || (android && !termux) {
            Self::Embedded
        } else {
            Self::Process
        }
    }
}

/// Uses [`LocalProcessBackend`] in Process mode and [`BuiltinBackend`] in Embedded mode.
#[derive(Clone)]
pub struct AdaptiveBackend {
    mode: ExecutionMode,
    local: LocalProcessBackend,
    builtin: BuiltinBackend,
}

impl AdaptiveBackend {
    pub fn new(mode: ExecutionMode) -> Self {
        Self {
            mode,
            local: LocalProcessBackend::new(),
            builtin: BuiltinBackend::new(),
        }
    }

    /// Construct using [`ExecutionMode::detect`].
    pub fn detect() -> Self {
        Self::new(ExecutionMode::detect())
    }

    pub fn mode(&self) -> ExecutionMode {
        self.mode
    }

    /// Registered built-in commands (read-only).
    pub fn builtin(&self) -> &BuiltinBackend {
        &self.builtin
    }

    /// Allow the host to register additional built-in commands (git, wasm, agent…).
    pub fn builtin_mut(&mut self) -> &mut BuiltinBackend {
        &mut self.builtin
    }
}

#[async_trait::async_trait]
impl ExecutionBackend for AdaptiveBackend {
    fn capabilities(&self) -> TerminalCapabilities {
        match self.mode {
            ExecutionMode::Process => TerminalCapabilities::FULL,
            ExecutionMode::Embedded => TerminalCapabilities::CONSTRAINED,
        }
    }

    fn builtin_catalog(&self) -> Vec<crate::BuiltinInfo> {
        // Always expose registered host builtins (git, …) for agent discovery.
        self.builtin.catalog()
    }

    async fn execute(&self, command: CommandSpec) -> Result<ProcessResult, TerminalError> {
        match self.mode {
            ExecutionMode::Process => self.local.execute(command).await,
            ExecutionMode::Embedded => self.builtin.execute(command).await,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn mode_decision_table() {
        use ExecutionMode::*;
        assert_eq!(ExecutionMode::decide(None, false, false, false), Process); // desktop
        assert_eq!(ExecutionMode::decide(None, true, false, false), Embedded); // iOS
        assert_eq!(ExecutionMode::decide(None, false, true, false), Embedded); // Android store
        assert_eq!(ExecutionMode::decide(None, false, true, true), Process); // Termux
        assert_eq!(
            ExecutionMode::decide(Some("process"), true, false, false),
            Process
        );
        assert_eq!(
            ExecutionMode::decide(Some("embedded"), false, false, false),
            Embedded
        );
        assert_eq!(
            ExecutionMode::decide(Some("nonsense"), false, false, false),
            Process
        );
    }

    #[test]
    fn capabilities_follow_mode() {
        let full = AdaptiveBackend::new(ExecutionMode::Process).capabilities();
        assert_eq!(full, TerminalCapabilities::FULL);
        assert!(full.supports_interactive());
        assert!(full.supports_execute());
        assert!(!full.is_constrained());

        let mobile = AdaptiveBackend::new(ExecutionMode::Embedded).capabilities();
        assert_eq!(mobile, TerminalCapabilities::CONSTRAINED);
        assert_eq!(mobile, TerminalCapabilities::EMBEDDED); // alias
        assert!(!mobile.supports_pty());
        assert!(!mobile.supports_process());
        assert!(mobile.supports_builtins());
        assert!(mobile.supports_execute()); // via builtins
        assert!(!mobile.supports_interactive());
        assert!(mobile.is_constrained());
    }

    #[test]
    fn surface_exposes_builtins_on_constrained_mode() {
        let backend = AdaptiveBackend::new(ExecutionMode::Embedded);
        // default builtins: cat, echo, ls, pwd (+ help in catalog)
        let surface =
            crate::TerminalSurface::new(backend.capabilities(), backend.builtin_catalog());
        assert!(surface.capabilities.is_constrained());
        assert!(surface.allow_execute());
        assert!(!surface.allow_interactive());
        assert!(surface.has_builtin("echo"));
        assert!(surface.has_builtin("help"));
        assert!(surface.has_builtin("ls"));
        assert!(!surface.has_builtin("git")); // host registers git later
        let names = surface.builtin_names();
        assert!(names.contains(&"pwd"));
    }

    #[tokio::test]
    async fn embedded_mode_does_not_run_real_programs() {
        let b = AdaptiveBackend::new(ExecutionMode::Embedded);
        let spec = crate::CommandBuilder::new("sh")
            .unwrap()
            .args(["-c", "echo real"])
            .build();
        let r = b.execute(spec).await.unwrap();
        assert_eq!(r.status.code(), Some(127));
    }
}
