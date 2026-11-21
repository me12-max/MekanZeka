//! MekanZeka Terminal v0.9.5
//!
//! Standalone process, PTY, session, event-bus and agent-tool execution layer
//! for MekanZeka.
//!
//! # Platform policy
//!
//! - **Desktop / Termux** → `ExecutionMode::Process` → [`TerminalCapabilities::FULL`]
//!   real process + interactive PTY (`OpenShell` / `RunUntilIdle`).
//! - **Mobile store (iOS / Android)** → `ExecutionMode::Embedded` →
//!   [`TerminalCapabilities::CONSTRAINED`]: **no PTY**, but one-shot allowlisted
//!   builtins (`git`, `ls`, `cat`, …) via [`BuiltinBackend`]. Host registers
//!   `GitBuiltin` at integration time.
//!
//! Mobile is a *constrained terminal*, not “no terminal”. Interactive shell
//! is desktop-only; git and similar workflows use `Execute` on both platforms.
//!
//! # Architecture
//!
//! ```text
//! Agent / UI
//!     │
//!     ▼
//! AgentTerminalTool          (stable facade + subscribe)
//!     │
//!     ▼
//! TerminalSessionManager     (session lifecycle + routing)
//!     │
//!     ├── Session (state machine)
//!     │     ├── Stateless / OneShot
//!     │     ├── InteractivePty
//!     │     └── PersistentShell
//!     │
//!     ▼
//! ExecutionBackend           (capability-aware)
//!     ├── LocalProcessBackend
//!     ├── BuiltinBackend
//!     └── AdaptiveBackend
//! ```
//!
//! The crate intentionally stays outside the MekanZeka `src/` tree until the
//! terminal API is stable enough to integrate.

mod adaptive;
mod backend;
mod builtin;
mod capabilities;
mod command;
mod environment;
mod errors;
mod event;
mod limits;
mod metrics;
mod process;
mod pty;
mod session;
mod tool;

pub use adaptive::{AdaptiveBackend, ExecutionMode};
pub use backend::{ExecutionBackend, LocalProcessBackend};
pub use builtin::{BuiltinBackend, BuiltinCommand, BuiltinInfo, BuiltinOutcome};
pub use capabilities::{TerminalCapabilities, TerminalSurface};
pub use command::{CommandBuilder, CommandSpec};
pub use environment::Environment;
pub use errors::{LimitKind, TerminalError};
pub use event::{TerminalEvent, TerminalEventBus};
pub use limits::ExecutionLimits;
pub use metrics::{TerminalMetrics, TerminalMetricsSnapshot};
pub use process::{ExitStatus, ProcessOutput, ProcessResult};
pub use pty::{PtyCommand, PtyEvent, PtyLimits, PtySession, PtySessionManager, PtySizeSpec};
pub use session::{
    BufferStats, BufferedRead, ManagerLimits, OutputCursor, RunUntilIdleResult, SessionId,
    SessionKind, SessionState, TerminalSession, TerminalSessionManager,
};
pub use tool::{AgentTerminalTool, TerminalToolRequest, TerminalToolResponse};
