//! Session identity, lifecycle state and manager limits.

use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};

static NEXT_SESSION_ID: AtomicU64 = AtomicU64::new(1);

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct SessionId(u64);

impl SessionId {
    pub(crate) fn new() -> Self {
        Self(NEXT_SESSION_ID.fetch_add(1, Ordering::Relaxed))
    }

    pub fn as_u64(self) -> u64 {
        self.0
    }
}

impl std::fmt::Display for SessionId {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.0)
    }
}

impl From<u64> for SessionId {
    fn from(value: u64) -> Self {
        Self(value)
    }
}

/// Explicit lifecycle state of a terminal session.
///
/// This is the foundation of the state machine introduced in v0.7.
/// Future phases will drive transitions more strictly and reject illegal
/// operations at the type / state level.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SessionState {
    /// Session exists, no interactive process attached.
    Idle,
    /// An interactive PTY is attached and running.
    Interactive,
    /// The attached process has exited (PTY may still be readable briefly).
    Exited,
    /// Session has been closed / removed; further operations are rejected.
    Closed,
}

/// What kind of interactive attachment the session currently has.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum SessionKind {
    /// No interactive attachment (one-shot `execute` only).
    #[default]
    Stateless,
    /// Raw interactive PTY (agent drives every byte).
    InteractivePty,
    /// Long-lived shell process; higher-level `run` / idle detection available.
    PersistentShell,
}

#[derive(Debug, Clone)]
pub struct TerminalSession {
    pub id: SessionId,
    pub cwd: Option<PathBuf>,
    /// Current lifecycle state.
    pub state: SessionState,
    /// Attachment kind (Stateless / InteractivePty / PersistentShell).
    pub kind: SessionKind,
}

/// Resource limits applied by [`TerminalSessionManager`].
#[derive(Debug, Clone)]
pub struct ManagerLimits {
    /// Maximum number of concurrent sessions (0 = unlimited).
    pub max_sessions: usize,
    /// Maximum number of concurrent interactive PTYs (0 = unlimited).
    pub max_ptys: usize,
    /// Maximum bytes collected by a single `run_until_idle` (0 = unlimited).
    pub max_run_output_bytes: usize,
    /// Per-session output buffer capacity for cursor reads (bytes).
    pub max_buffer_bytes: usize,
}

impl Default for ManagerLimits {
    fn default() -> Self {
        Self {
            max_sessions: 64,
            max_ptys: 16,
            max_run_output_bytes: 2 * 1024 * 1024,
            max_buffer_bytes: 1024 * 1024,
        }
    }
}

impl ManagerLimits {
    pub fn unlimited() -> Self {
        Self {
            max_sessions: 0,
            max_ptys: 0,
            max_run_output_bytes: 0,
            max_buffer_bytes: 8 * 1024 * 1024,
        }
    }
}

/// Outcome of [`crate::TerminalSessionManager::run_until_idle`] /
/// [`crate::TerminalSessionManager::wait_until_idle`].
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RunUntilIdleResult {
    /// Bytes observed while waiting.
    pub output: Vec<u8>,
    /// True if the overall timeout elapsed before a clean idle window.
    pub timed_out: bool,
    /// True if a quiet period of `idle_ms` was observed.
    pub idle_reached: bool,
    /// True if the PTY child exited during the wait.
    pub exited: bool,
}

impl RunUntilIdleResult {
    pub fn output_string(&self) -> String {
        String::from_utf8_lossy(&self.output).into_owned()
    }
}

/// Monotonic cursor into a session output buffer.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct OutputCursor(pub u64);

impl OutputCursor {
    pub fn as_u64(self) -> u64 {
        self.0
    }
}

/// Incremental read from the session output buffer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BufferedRead {
    pub data: Vec<u8>,
    pub cursor: OutputCursor,
    /// True if the buffer dropped older data (cursor was behind the retained window).
    pub truncated: bool,
}
