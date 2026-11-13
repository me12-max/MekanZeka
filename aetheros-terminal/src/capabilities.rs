/// Capabilities of an execution backend.
///
/// UI and agent policy use this to enable/disable actions.
///
/// # Profiles
///
/// | Profile | Where | process | pty | builtins |
/// |---------|-------|---------|-----|----------|
/// | [`FULL`] | Desktop / Termux / server | yes | yes | yes |
/// | [`CONSTRAINED`] | Mobile store (iOS / Android) | no | no | **yes** — git, ls, … |
/// | [`EMBEDDED`] | alias of [`CONSTRAINED`] | no | no | yes |
///
/// Mobile is **not** a full terminal. It is a constrained, allowlisted command
/// runner (git + safe file helpers) with no interactive PTY. Desktop keeps the
/// real shell / PTY path.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct TerminalCapabilities {
    /// Can spawn external processes (`fork/exec`)?
    pub spawns_process: bool,
    /// Can open an interactive PTY session?
    pub pty: bool,
    /// Can run registered in-process builtins (`git`, `ls`, `echo`, …)?
    pub builtins: bool,
}

impl TerminalCapabilities {
    /// Desktop / Termux / server: real processes + interactive PTY.
    pub const FULL: Self = Self {
        spawns_process: true,
        pty: true,
        builtins: true,
    };

    /// Mobile store: no process, no PTY — only allowlisted builtins (git, …).
    ///
    /// This is the intentional mobile terminal surface: one-shot commands
    /// through [`crate::BuiltinBackend`], not an interactive shell.
    pub const CONSTRAINED: Self = Self {
        spawns_process: false,
        pty: false,
        builtins: true,
    };

    /// Alias of [`CONSTRAINED`] (historical name from 0.7/0.8).
    pub const EMBEDDED: Self = Self::CONSTRAINED;

    pub fn supports_pty(&self) -> bool {
        self.pty
    }

    pub fn supports_process(&self) -> bool {
        self.spawns_process
    }

    pub fn supports_builtins(&self) -> bool {
        self.builtins
    }

    /// Interactive shell / PTY workflows (`OpenShell`, `RunUntilIdle`, …).
    pub fn supports_interactive(&self) -> bool {
        self.pty
    }

    /// One-shot `execute` is available (process and/or builtins).
    pub fn supports_execute(&self) -> bool {
        self.spawns_process || self.builtins
    }

    /// Mobile-style constrained runner (builtins only).
    pub fn is_constrained(&self) -> bool {
        !self.spawns_process && !self.pty && self.builtins
    }
}

/// Declarative snapshot of what this terminal layer can do right now.
///
/// Agents and UI should gate actions on this structure instead of probing by
/// trial-and-error or parsing `help` text.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TerminalSurface {
    pub capabilities: TerminalCapabilities,
    /// Registered builtins (`git`, `ls`, …). Empty when none are registered.
    pub builtins: Vec<crate::BuiltinInfo>,
}

impl TerminalSurface {
    pub fn new(capabilities: TerminalCapabilities, builtins: Vec<crate::BuiltinInfo>) -> Self {
        Self {
            capabilities,
            builtins,
        }
    }

    /// Interactive shell actions (`OpenShell`, `RunUntilIdle`, …).
    pub fn allow_interactive(&self) -> bool {
        self.capabilities.supports_interactive()
    }

    /// One-shot `Execute` (process and/or builtins).
    pub fn allow_execute(&self) -> bool {
        self.capabilities.supports_execute()
    }

    pub fn builtin_names(&self) -> Vec<&str> {
        self.builtins.iter().map(|b| b.name.as_str()).collect()
    }

    pub fn has_builtin(&self, name: &str) -> bool {
        self.builtins.iter().any(|b| b.name == name)
    }
}
