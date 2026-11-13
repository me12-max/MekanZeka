use std::path::PathBuf;

use crate::session::{SessionId, SessionState};

/// Kind of manager-level resource limit.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LimitKind {
    Sessions,
    Ptys,
}

impl std::fmt::Display for LimitKind {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::Sessions => write!(f, "sessions"),
            Self::Ptys => write!(f, "ptys"),
        }
    }
}

#[derive(Debug, thiserror::Error)]
pub enum TerminalError {
    #[error("failed to spawn process: {0}")]
    Spawn(#[source] std::io::Error),

    #[error("failed to read process output: {0}")]
    Io(#[source] std::io::Error),

    #[error("process timed out after {0:?}")]
    Timeout(std::time::Duration),

    #[error("process was cancelled")]
    Cancelled,

    #[error("working directory does not exist: {0}")]
    InvalidWorkingDirectory(PathBuf),

    #[error("output exceeded the configured limit of {0} bytes")]
    OutputLimitExceeded(usize),

    #[error("invalid command: {0}")]
    InvalidCommand(String),

    #[error("operation not supported in this environment: {0}")]
    Unsupported(String),

    #[error("unknown terminal session: {0}")]
    UnknownSession(SessionId),

    #[error("session {session} is in state {current:?}; expected {expected}")]
    InvalidState {
        session: SessionId,
        current: SessionState,
        expected: &'static str,
    },

    #[error("{kind} limit exceeded ({limit})")]
    LimitExceeded { kind: LimitKind, limit: usize },
}
