//! Terminal sessions: lifecycle, PTY attachment and persistent shell.

mod buffer;
mod shell;
mod state;

pub use buffer::BufferStats;
pub use state::{
    BufferedRead, ManagerLimits, OutputCursor, RunUntilIdleResult, SessionId, SessionKind,
    SessionState, TerminalSession,
};

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use tokio::sync::Mutex as AsyncMutex;

use crate::errors::LimitKind;
use crate::{
    CommandSpec, ExecutionBackend, LocalProcessBackend, ProcessResult, PtyCommand, PtyEvent,
    PtySession, PtySessionManager, PtySizeSpec, TerminalError, TerminalEvent, TerminalEventBus,
    TerminalMetrics,
};

use self::buffer::SessionOutputBuffer;
use self::shell::default_shell_command;

/// Owns terminal sessions and provides one stable control surface for agents.
///
/// A session can be used for one-shot process execution through `execute`, or
/// attached to an interactive PTY through `open_pty` / `open_shell`.
pub struct TerminalSessionManager<B = LocalProcessBackend> {
    backend: Arc<B>,
    pty_manager: PtySessionManager,
    sessions: Arc<Mutex<HashMap<SessionId, TerminalSession>>>,
    ptys: Arc<Mutex<HashMap<SessionId, Arc<AsyncMutex<PtySession>>>>>,
    buffers: Arc<Mutex<HashMap<SessionId, SessionOutputBuffer>>>,
    events: TerminalEventBus,
    limits: ManagerLimits,
    metrics: Arc<TerminalMetrics>,
}

impl TerminalSessionManager<LocalProcessBackend> {
    pub fn local() -> Self {
        Self::new(LocalProcessBackend::new())
    }
}

impl<B> TerminalSessionManager<B>
where
    B: ExecutionBackend + 'static,
{
    pub fn new(backend: B) -> Self {
        Self::with_limits(backend, ManagerLimits::default())
    }

    pub fn with_limits(backend: B, limits: ManagerLimits) -> Self {
        let pty_manager = PtySessionManager::new().max_sessions(limits.max_ptys);
        Self {
            backend: Arc::new(backend),
            pty_manager,
            sessions: Arc::new(Mutex::new(HashMap::new())),
            ptys: Arc::new(Mutex::new(HashMap::new())),
            buffers: Arc::new(Mutex::new(HashMap::new())),
            events: TerminalEventBus::new(),
            limits,
            metrics: Arc::new(TerminalMetrics::new()),
        }
    }

    pub fn with_pty_size(backend: B, size: PtySizeSpec) -> Self {
        let limits = ManagerLimits::default();
        let pty_manager = PtySessionManager::with_size(size).max_sessions(limits.max_ptys);
        Self {
            backend: Arc::new(backend),
            pty_manager,
            sessions: Arc::new(Mutex::new(HashMap::new())),
            ptys: Arc::new(Mutex::new(HashMap::new())),
            buffers: Arc::new(Mutex::new(HashMap::new())),
            events: TerminalEventBus::new(),
            limits,
            metrics: Arc::new(TerminalMetrics::new()),
        }
    }

    /// Configure per-PTY output and wall-clock lifetime limits.
    pub fn with_pty_resource_limits(backend: B, pty_limits: crate::PtyLimits) -> Self {
        let limits = ManagerLimits::default();
        let pty_manager = PtySessionManager::with_limits(pty_limits).max_sessions(limits.max_ptys);
        Self {
            backend: Arc::new(backend),
            pty_manager,
            sessions: Arc::new(Mutex::new(HashMap::new())),
            ptys: Arc::new(Mutex::new(HashMap::new())),
            buffers: Arc::new(Mutex::new(HashMap::new())),
            events: TerminalEventBus::new(),
            limits,
            metrics: Arc::new(TerminalMetrics::new()),
        }
    }

    /// Configure both PTY dimensions and per-PTY resource limits.
    pub fn with_pty_size_and_resource_limits(
        backend: B,
        size: PtySizeSpec,
        pty_limits: crate::PtyLimits,
    ) -> Self {
        let limits = ManagerLimits::default();
        let pty_manager =
            PtySessionManager::with_size_and_limits(size, pty_limits).max_sessions(limits.max_ptys);
        Self {
            backend: Arc::new(backend),
            pty_manager,
            sessions: Arc::new(Mutex::new(HashMap::new())),
            ptys: Arc::new(Mutex::new(HashMap::new())),
            buffers: Arc::new(Mutex::new(HashMap::new())),
            events: TerminalEventBus::new(),
            limits,
            metrics: Arc::new(TerminalMetrics::new()),
        }
    }

    /// Configure manager admission/buffer limits AND per-PTY resource limits
    /// together (host policy files set both).
    pub fn with_configured_limits(
        backend: B,
        limits: ManagerLimits,
        pty_limits: crate::PtyLimits,
    ) -> Self {
        let pty_manager = PtySessionManager::with_limits(pty_limits).max_sessions(limits.max_ptys);
        Self {
            backend: Arc::new(backend),
            pty_manager,
            sessions: Arc::new(Mutex::new(HashMap::new())),
            ptys: Arc::new(Mutex::new(HashMap::new())),
            buffers: Arc::new(Mutex::new(HashMap::new())),
            events: TerminalEventBus::new(),
            limits,
            metrics: Arc::new(TerminalMetrics::new()),
        }
    }

    /// Process-local metrics snapshot.
    pub fn metrics(&self) -> crate::TerminalMetricsSnapshot {
        self.metrics.snapshot()
    }

    pub fn create(&self, cwd: Option<PathBuf>) -> Result<TerminalSession, TerminalError> {
        // Capacity check and insertion must be one atomic critical section.
        // Concurrent callers must not both observe the same free slot.
        let mut sessions = self.sessions.lock().expect("session mutex poisoned");
        if self.limits.max_sessions > 0 && sessions.len() >= self.limits.max_sessions {
            self.metrics.inc_limit_rejections();
            return Err(TerminalError::LimitExceeded {
                kind: LimitKind::Sessions,
                limit: self.limits.max_sessions,
            });
        }

        let session = TerminalSession {
            id: SessionId::new(),
            cwd,
            state: SessionState::Idle,
            kind: SessionKind::Stateless,
        };
        sessions.insert(session.id, session.clone());
        drop(sessions);
        self.metrics.inc_sessions_created();
        self.events.publish(TerminalEvent::SessionCreated {
            session_id: session.id,
        });
        #[cfg(feature = "tracing")]
        tracing::debug!(session_id = ?session.id, "session created");
        Ok(session)
    }

    pub fn remove(&self, id: SessionId) -> Option<TerminalSession> {
        let _ = self
            .buffers
            .lock()
            .expect("buffer map mutex poisoned")
            .remove(&id);

        let had_pty = if let Some(pty) = self
            .ptys
            .lock()
            .expect("pty map mutex poisoned")
            .remove(&id)
        {
            if let Ok(pty) = pty.try_lock() {
                let _ = pty.kill();
            }
            self.events
                .publish(TerminalEvent::PtyDetached { session_id: id });
            true
        } else {
            false
        };

        let mut sessions = self.sessions.lock().expect("session mutex poisoned");
        if let Some(mut session) = sessions.remove(&id) {
            session.state = SessionState::Closed;
            self.metrics.inc_sessions_removed();
            if had_pty {
                self.metrics.inc_ptys_closed();
            }
            self.events
                .publish(TerminalEvent::SessionRemoved { session_id: id });
            #[cfg(feature = "tracing")]
            tracing::debug!(session_id = ?id, "session removed");
            Some(session)
        } else {
            None
        }
    }

    pub fn get(&self, id: SessionId) -> Option<TerminalSession> {
        self.sessions
            .lock()
            .expect("session mutex poisoned")
            .get(&id)
            .cloned()
    }

    pub fn has_pty(&self, id: SessionId) -> bool {
        self.ptys
            .lock()
            .expect("pty map mutex poisoned")
            .contains_key(&id)
    }

    /// Subscribe to the terminal-wide event stream.
    ///
    /// Events are broadcast to all current subscribers; new subscribers only
    /// receive events published after subscription.
    pub fn subscribe(&self) -> tokio::sync::broadcast::Receiver<TerminalEvent> {
        self.events.subscribe()
    }

    pub async fn execute(
        &self,
        session: &TerminalSession,
        mut command: CommandSpec,
    ) -> Result<ProcessResult, TerminalError> {
        self.ensure_session(session.id)?;

        if command.cwd.is_none() {
            command.cwd = session.cwd.clone();
        }

        let result = self.backend.execute(command).await;
        if result.is_ok() {
            self.metrics.inc_commands_executed();
        }
        #[cfg(feature = "tracing")]
        tracing::debug!(session_id = ?session.id, ok = result.is_ok(), "execute finished");
        result
    }

    /// Capabilities of the active backend (UI/agent actions are gated by this).
    pub fn capabilities(&self) -> crate::TerminalCapabilities {
        self.backend.capabilities()
    }

    /// Declarative surface for agents/UI: capabilities + builtin catalog.
    pub fn surface(&self) -> crate::TerminalSurface {
        crate::TerminalSurface::new(self.backend.capabilities(), self.backend.builtin_catalog())
    }

    /// Registered builtin command catalog (empty on pure process backends).
    pub fn builtin_catalog(&self) -> Vec<crate::BuiltinInfo> {
        self.backend.builtin_catalog()
    }

    /// Attach an interactive PTY to an existing terminal session.
    pub fn open_pty(
        &self,
        session: &TerminalSession,
        mut command: PtyCommand,
    ) -> Result<(), TerminalError> {
        self.ensure_session(session.id)?;

        // State machine: only Idle sessions may open a PTY.
        {
            let sessions = self.sessions.lock().expect("session mutex poisoned");
            if let Some(s) = sessions.get(&session.id) {
                if s.state != SessionState::Idle {
                    return Err(TerminalError::InvalidState {
                        session: session.id,
                        current: s.state,
                        expected: "Idle",
                    });
                }
            }
        }

        if !self.backend.capabilities().pty {
            return Err(TerminalError::Unsupported(
                "interactive PTY is not available in this environment \
                 (constrained/mobile mode — use Execute for git and other builtins)"
                    .into(),
            ));
        }

        if command.cwd.is_none() {
            command.cwd = session.cwd.clone();
        }

        // Hold the PTY map lock through capacity check, spawn and insertion.
        // This prevents concurrent opens from exceeding max_ptys or attaching
        // duplicate PTYs to the same session. PTY spawn is synchronous.
        let mut ptys = self.ptys.lock().expect("pty map mutex poisoned");
        if ptys.contains_key(&session.id) {
            return Err(TerminalError::InvalidCommand(
                "session already has an interactive PTY".into(),
            ));
        }
        if self.limits.max_ptys > 0 && ptys.len() >= self.limits.max_ptys {
            self.metrics.inc_limit_rejections();
            return Err(TerminalError::LimitExceeded {
                kind: LimitKind::Ptys,
                limit: self.limits.max_ptys,
            });
        }

        let pty = self.pty_manager.spawn(command)?;
        let handle = Arc::new(AsyncMutex::new(pty));
        let pty_events = handle
            .try_lock()
            .map_err(|_| {
                TerminalError::InvalidCommand("PTY lock unavailable during attach".into())
            })?
            .subscribe();
        ptys.insert(session.id, handle);
        drop(ptys);

        self.buffers
            .lock()
            .expect("buffer map mutex poisoned")
            .insert(
                session.id,
                SessionOutputBuffer::new(self.limits.max_buffer_bytes.max(1)),
            );

        // Transition session state to Interactive and record kind.
        let from_state = {
            let mut sessions = self.sessions.lock().expect("session mutex poisoned");
            if let Some(s) = sessions.get_mut(&session.id) {
                let from = s.state;
                s.state = SessionState::Interactive;
                s.kind = SessionKind::InteractivePty;
                from
            } else {
                SessionState::Idle
            }
        };
        self.metrics.inc_ptys_opened();
        self.events.publish(TerminalEvent::StateChanged {
            session_id: session.id,
            from: from_state,
            to: SessionState::Interactive,
        });
        self.events.publish(TerminalEvent::KindChanged {
            session_id: session.id,
            kind: SessionKind::InteractivePty,
        });
        #[cfg(feature = "tracing")]
        tracing::debug!(session_id = ?session.id, "pty attached");

        let bus = self.events.clone();
        let sessions_for_bridge = Arc::clone(&self.sessions);
        let buffers_for_bridge = Arc::clone(&self.buffers);
        let metrics_for_bridge = Arc::clone(&self.metrics);
        let session_id = session.id;
        tokio::spawn(async move {
            let mut events = pty_events;
            loop {
                match events.recv().await {
                    Ok(event) => {
                        if let PtyEvent::Output(ref data) = event {
                            if let Ok(mut map) = buffers_for_bridge.lock() {
                                if let Some(buf) = map.get_mut(&session_id) {
                                    let before = buf.dropped_bytes();
                                    if buf.append(data) {
                                        let dropped = buf.dropped_bytes().saturating_sub(before);
                                        metrics_for_bridge.record_buffer_truncation(dropped);
                                        bus.publish(TerminalEvent::BufferTruncated {
                                            session_id,
                                            dropped_bytes: dropped,
                                        });
                                    }
                                }
                            }
                        }
                        let is_exit = matches!(event, PtyEvent::Exited(_));
                        bus.publish(TerminalEvent::from_pty(session_id, event));
                        if is_exit {
                            if let Ok(mut guard) = sessions_for_bridge.lock() {
                                if let Some(s) = guard.get_mut(&session_id) {
                                    if s.state == SessionState::Interactive {
                                        s.state = SessionState::Exited;
                                        bus.publish(TerminalEvent::StateChanged {
                                            session_id,
                                            from: SessionState::Interactive,
                                            to: SessionState::Exited,
                                        });
                                    }
                                }
                            }
                        }
                    }
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => continue,
                    Err(tokio::sync::broadcast::error::RecvError::Closed) => break,
                }
            }
        });

        self.events
            .publish(TerminalEvent::PtyAttached { session_id });
        Ok(())
    }

    /// Receive the next event from an interactive session.
    pub async fn recv(&self, id: SessionId) -> Result<Option<PtyEvent>, TerminalError> {
        let pty = self.pty_handle(id)?;
        let mut pty = pty.lock().await;
        Ok(pty.recv().await)
    }

    pub async fn write(&self, id: SessionId, bytes: &[u8]) -> Result<(), TerminalError> {
        let pty = self.pty_handle(id)?;
        let pty = pty.lock().await;
        pty.write(bytes)
    }

    pub async fn write_str(&self, id: SessionId, text: &str) -> Result<(), TerminalError> {
        self.write(id, text.as_bytes()).await
    }

    pub async fn interrupt(&self, id: SessionId) -> Result<(), TerminalError> {
        let pty = self.pty_handle(id)?;
        let pty = pty.lock().await;
        pty.interrupt()
    }

    pub async fn eof(&self, id: SessionId) -> Result<(), TerminalError> {
        let pty = self.pty_handle(id)?;
        let pty = pty.lock().await;
        pty.eof()
    }

    pub async fn resize(&self, id: SessionId, size: PtySizeSpec) -> Result<(), TerminalError> {
        let pty = self.pty_handle(id)?;
        let pty = pty.lock().await;
        pty.resize(size)
    }

    pub async fn kill(&self, id: SessionId) -> Result<(), TerminalError> {
        let pty = self.pty_handle(id)?;
        let pty = pty.lock().await;
        pty.kill()
    }

    pub async fn close(&self, id: SessionId) -> Result<(), TerminalError> {
        let pty = self.pty_handle(id)?;
        let pty = pty.lock().await;
        pty.close()
    }

    /// Detach the PTY from the manager without killing the underlying process.
    ///
    /// This is useful when a higher layer wants to transfer ownership. Normal
    /// agent workflows should prefer `kill` or `close` followed by `remove`.
    pub fn detach_pty(&self, id: SessionId) -> bool {
        let detached = self
            .ptys
            .lock()
            .expect("pty map mutex poisoned")
            .remove(&id)
            .is_some();

        if detached {
            self.events
                .publish(TerminalEvent::PtyDetached { session_id: id });
        }

        detached
    }

    /// Open a long-lived interactive shell (bash/sh/cmd) and mark the session
    /// as `PersistentShell`. This is the foundation for agent-friendly
    /// `run` / idle-detection workflows.
    ///
    /// Desktop only: requires `TerminalCapabilities::pty`. On mobile/embedded
    /// the call fails with `TerminalError::Unsupported`.
    pub fn open_shell(
        &self,
        session: &TerminalSession,
        shell: Option<PtyCommand>,
    ) -> Result<(), TerminalError> {
        let command = shell.unwrap_or_else(default_shell_command);
        self.open_pty(session, command)?;
        if let Some(s) = self
            .sessions
            .lock()
            .expect("session mutex poisoned")
            .get_mut(&session.id)
        {
            s.kind = SessionKind::PersistentShell;
        }
        self.events.publish(TerminalEvent::KindChanged {
            session_id: session.id,
            kind: SessionKind::PersistentShell,
        });
        Ok(())
    }

    /// Write a command line and collect output until idle or timeout.
    ///
    /// See [`Self::wait_until_idle`] for the shared wait logic. A trailing
    /// newline is appended when missing.
    pub async fn run_until_idle(
        &self,
        id: SessionId,
        command_line: &str,
        idle_ms: u64,
        timeout_ms: u64,
    ) -> Result<RunUntilIdleResult, TerminalError> {
        self.ensure_session(id)?;
        let _ = self.pty_handle(id)?;

        let mut payload = command_line.as_bytes().to_vec();
        if !payload.ends_with(b"\n") {
            payload.push(b'\n');
        }
        self.write(id, &payload).await?;
        self.wait_until_idle(id, idle_ms, timeout_ms).await
    }

    /// Wait until the session is quiet for `idle_ms` or `timeout_ms` elapses.
    ///
    /// Does not write anything to the PTY. Useful after `OpenShell` to drain
    /// the initial prompt, or after an interrupt.
    pub async fn wait_until_idle(
        &self,
        id: SessionId,
        idle_ms: u64,
        timeout_ms: u64,
    ) -> Result<RunUntilIdleResult, TerminalError> {
        self.ensure_session(id)?;
        let _ = self.pty_handle(id)?;

        let idle = std::time::Duration::from_millis(idle_ms.max(10));
        let overall = std::time::Duration::from_millis(timeout_ms.max(idle_ms));
        let deadline = tokio::time::Instant::now() + overall;

        let mut collected = Vec::new();
        let mut last_data = tokio::time::Instant::now();
        let mut exited = false;
        let mut idle_reached = false;
        let mut timed_out = false;

        loop {
            let remaining = deadline.saturating_duration_since(tokio::time::Instant::now());
            if remaining.is_zero() {
                timed_out = !idle_reached && !exited;
                break;
            }

            let wait = idle.min(remaining);
            match tokio::time::timeout(wait, self.recv(id)).await {
                Ok(Ok(Some(PtyEvent::Output(data)))) => {
                    if self.limits.max_run_output_bytes > 0
                        && collected.len().saturating_add(data.len())
                            > self.limits.max_run_output_bytes
                    {
                        return Err(TerminalError::OutputLimitExceeded(
                            self.limits.max_run_output_bytes,
                        ));
                    }
                    collected.extend_from_slice(&data);
                    last_data = tokio::time::Instant::now();
                }
                Ok(Ok(Some(PtyEvent::Exited(_)))) => {
                    exited = true;
                    break;
                }
                Ok(Ok(None)) => {
                    exited = true;
                    break;
                }
                Ok(Err(e)) => return Err(e),
                Err(_) => {
                    if last_data.elapsed() >= idle {
                        idle_reached = true;
                        break;
                    }
                }
            }
        }

        self.metrics.inc_shell_runs();
        #[cfg(feature = "tracing")]
        tracing::debug!(
            session_id = %id,
            bytes = collected.len(),
            idle_reached,
            timed_out,
            exited,
            "wait_until_idle finished"
        );

        Ok(RunUntilIdleResult {
            output: collected,
            timed_out,
            idle_reached,
            exited,
        })
    }

    fn ensure_session(&self, id: SessionId) -> Result<(), TerminalError> {
        let sessions = self.sessions.lock().expect("session mutex poisoned");
        match sessions.get(&id) {
            Some(s) if s.state == SessionState::Closed => Err(TerminalError::InvalidState {
                session: id,
                current: SessionState::Closed,
                expected: "active session",
            }),
            Some(_) => Ok(()),
            None => Err(TerminalError::UnknownSession(id)),
        }
    }

    /// Current lifecycle state of a session, if it still exists.
    pub fn state(&self, id: SessionId) -> Option<SessionState> {
        self.sessions
            .lock()
            .expect("session mutex poisoned")
            .get(&id)
            .map(|s| s.state)
    }

    /// Number of sessions currently tracked by the manager.
    pub fn session_count(&self) -> usize {
        self.sessions.lock().expect("session mutex poisoned").len()
    }

    /// Snapshot of all known sessions (id, cwd, state, kind).
    pub fn list(&self) -> Vec<TerminalSession> {
        self.sessions
            .lock()
            .expect("session mutex poisoned")
            .values()
            .cloned()
            .collect()
    }

    /// Read bytes from the session output buffer starting at `cursor`.
    ///
    /// The returned cursor should be stored by the agent and passed on the
    /// next call for incremental consumption. If the buffer has discarded
    /// older data, `truncated` is set and reading starts at the retained window.
    pub fn read_buffered(
        &self,
        id: SessionId,
        cursor: OutputCursor,
    ) -> Result<BufferedRead, TerminalError> {
        self.ensure_session(id)?;
        let buffers = self.buffers.lock().expect("buffer map mutex poisoned");
        let buf = buffers
            .get(&id)
            .ok_or_else(|| TerminalError::InvalidState {
                session: id,
                current: self.state(id).unwrap_or(SessionState::Idle),
                expected: "session with output buffer (open PTY first)",
            })?;
        Ok(buf.read_from(cursor))
    }

    /// Output-buffer diagnostics for a session (None if no buffer yet).
    pub fn buffer_stats(&self, id: SessionId) -> Option<BufferStats> {
        self.buffers
            .lock()
            .expect("buffer map mutex poisoned")
            .get(&id)
            .map(|b| b.stats())
    }

    fn pty_handle(&self, id: SessionId) -> Result<Arc<AsyncMutex<PtySession>>, TerminalError> {
        self.ensure_session(id)?;

        // Allow I/O while Interactive or briefly after Exited (drain window).
        if let Some(state) = self.state(id) {
            if !matches!(state, SessionState::Interactive | SessionState::Exited) {
                return Err(TerminalError::InvalidState {
                    session: id,
                    current: state,
                    expected: "Interactive or Exited",
                });
            }
        }

        self.ptys
            .lock()
            .expect("pty map mutex poisoned")
            .get(&id)
            .cloned()
            .ok_or_else(|| TerminalError::InvalidState {
                session: id,
                current: self.state(id).unwrap_or(SessionState::Idle),
                expected: "session with interactive PTY",
            })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::CommandBuilder;
    use std::time::Duration;

    #[tokio::test]
    async fn executes_command_in_session() {
        let manager = TerminalSessionManager::local();
        let session = manager.create(Some(std::env::temp_dir())).unwrap();

        let command = if cfg!(windows) {
            CommandBuilder::new("cmd")
                .unwrap()
                .args(vec!["/C".to_string(), "hello".to_string()])
                .build()
        } else {
            CommandBuilder::new("echo").unwrap().arg("hello").build()
        };

        let result = manager.execute(&session, command).await.unwrap();
        assert!(result.status.success());
        assert!(result.output.stdout_string().contains("hello"));
    }

    #[tokio::test]
    async fn manages_interactive_pty_lifecycle() {
        let manager = TerminalSessionManager::local();
        let session = manager.create(Some(std::env::temp_dir())).unwrap();

        let shell = if cfg!(windows) {
            PtyCommand::new("cmd").arg("/Q")
        } else {
            PtyCommand::new("sh")
        };

        manager.open_pty(&session, shell).unwrap();
        assert!(manager.has_pty(session.id));

        manager
            .write_str(session.id, "printf 'manager-ok\\n'; exit\n")
            .await
            .unwrap();

        let mut saw_output = false;
        let mut saw_exit = false;

        for _ in 0..40 {
            match tokio::time::timeout(Duration::from_millis(250), manager.recv(session.id)).await {
                Ok(Ok(Some(PtyEvent::Output(bytes)))) => {
                    if String::from_utf8_lossy(&bytes).contains("manager-ok") {
                        saw_output = true;
                    }
                }
                Ok(Ok(Some(PtyEvent::Exited(_)))) => {
                    saw_exit = true;
                    break;
                }
                Ok(Ok(None)) => break,
                Ok(Err(error)) => panic!("unexpected PTY error: {error}"),
                Err(_) => continue,
            }
        }

        assert!(saw_output);
        assert!(saw_exit);

        let removed = manager.remove(session.id);
        assert!(removed.is_some());
        assert!(!manager.has_pty(session.id));
    }

    #[tokio::test]
    async fn rejects_second_pty_for_same_session() {
        let manager = TerminalSessionManager::local();
        let session = manager.create(None).unwrap();

        let shell = if cfg!(windows) {
            PtyCommand::new("cmd").arg("/Q")
        } else {
            PtyCommand::new("sh")
        };

        manager.open_pty(&session, shell.clone()).unwrap();
        let second = manager.open_pty(&session, shell);
        assert!(second.is_err());

        manager.kill(session.id).await.unwrap();
        manager.remove(session.id);
    }

    #[tokio::test]
    async fn event_bus_observes_session_and_pty_events() {
        let manager = TerminalSessionManager::local();
        let mut events = manager.subscribe();
        let session = manager.create(Some(std::env::temp_dir())).unwrap();

        match events.recv().await.unwrap() {
            TerminalEvent::SessionCreated { session_id } => assert_eq!(session_id, session.id),
            other => panic!("unexpected event: {other:?}"),
        }

        manager
            .open_pty(
                &session,
                if cfg!(windows) {
                    PtyCommand::new("cmd").arg("/Q")
                } else {
                    PtyCommand::new("sh")
                },
            )
            .unwrap();

        // open_pty emits StateChanged → KindChanged → PtyAttached (order fixed).
        let mut saw_attached = false;
        for _ in 0..8 {
            match events.recv().await.unwrap() {
                TerminalEvent::StateChanged {
                    session_id,
                    from,
                    to,
                } => {
                    assert_eq!(session_id, session.id);
                    assert_eq!(from, SessionState::Idle);
                    assert_eq!(to, SessionState::Interactive);
                }
                TerminalEvent::KindChanged { session_id, kind } => {
                    assert_eq!(session_id, session.id);
                    assert_eq!(kind, SessionKind::InteractivePty);
                }
                TerminalEvent::PtyAttached { session_id } => {
                    assert_eq!(session_id, session.id);
                    saw_attached = true;
                    break;
                }
                other => panic!("unexpected event before PtyAttached: {other:?}"),
            }
        }
        assert!(saw_attached, "PtyAttached was not observed");

        manager
            .write_str(session.id, "printf 'event-ok\n'; exit\n")
            .await
            .unwrap();

        let mut saw_output = false;
        let mut saw_exit = false;
        for _ in 0..40 {
            match tokio::time::timeout(Duration::from_millis(250), events.recv()).await {
                Ok(Ok(TerminalEvent::PtyOutput { session_id, data })) => {
                    assert_eq!(session_id, session.id);
                    if String::from_utf8_lossy(&data).contains("event-ok") {
                        saw_output = true;
                    }
                }
                Ok(Ok(TerminalEvent::PtyExited { session_id, .. })) => {
                    assert_eq!(session_id, session.id);
                    saw_exit = true;
                    break;
                }
                Ok(Ok(_)) => {}
                Ok(Err(error)) => panic!("event bus error: {error}"),
                Err(_) => continue,
            }
        }

        assert!(saw_output, "event bus did not observe PTY output");
        assert!(saw_exit, "event bus did not observe PTY exit");

        manager.remove(session.id);
        // Delayed PtyOutput events may arrive after PtyExited; ordering is
        // only guaranteed for Detached → Removed.
        let mut saw_detached = false;
        loop {
            match events.recv().await.unwrap() {
                TerminalEvent::PtyOutput { .. }
                | TerminalEvent::StateChanged { .. }
                | TerminalEvent::KindChanged { .. }
                | TerminalEvent::BufferTruncated { .. } => continue,
                TerminalEvent::PtyDetached { session_id } => {
                    assert_eq!(session_id, session.id);
                    saw_detached = true;
                }
                TerminalEvent::SessionRemoved { session_id } => {
                    assert_eq!(session_id, session.id);
                    assert!(saw_detached, "SessionRemoved arrived before PtyDetached");
                    break;
                }
                other => panic!("unexpected event: {other:?}"),
            }
        }
    }

    #[tokio::test]
    async fn unknown_session_is_rejected() {
        let manager = TerminalSessionManager::local();
        let session = TerminalSession {
            id: SessionId::from(9_999_999),
            cwd: None,
            state: SessionState::Idle,
            kind: SessionKind::Stateless,
        };

        let command = CommandBuilder::new(if cfg!(windows) { "cmd" } else { "echo" })
            .unwrap()
            .arg("hello")
            .build();

        assert!(manager.execute(&session, command).await.is_err());
        assert!(manager.write_str(session.id, "hello").await.is_err());
    }

    #[tokio::test]
    async fn state_machine_enforces_transitions() {
        if cfg!(windows) {
            return;
        }

        let manager = TerminalSessionManager::local();
        let session = manager.create(None).unwrap();
        assert_eq!(manager.state(session.id), Some(SessionState::Idle));

        // Cannot write before a PTY is attached.
        assert!(manager.write_str(session.id, "hi").await.is_err());

        let shell = PtyCommand::new("cat");
        manager.open_pty(&session, shell).unwrap();
        assert_eq!(manager.state(session.id), Some(SessionState::Interactive));

        // Second open_pty must be rejected (state is no longer Idle).
        let err = manager.open_pty(&session, PtyCommand::new("cat"));
        assert!(err.is_err(), "second open_pty should fail");

        // Write should succeed while Interactive.
        manager.write_str(session.id, "hello\n").await.unwrap();

        manager.kill(session.id).await.unwrap();

        // Give the event bridge a moment to observe exit.
        for _ in 0..20 {
            if manager.state(session.id) == Some(SessionState::Exited) {
                break;
            }
            tokio::time::sleep(Duration::from_millis(25)).await;
        }
        // State may be Exited or still Interactive depending on timing;
        // the important invariant is that we never go back to Idle without remove.
        let st = manager.state(session.id);
        assert!(
            matches!(
                st,
                Some(SessionState::Interactive) | Some(SessionState::Exited)
            ),
            "unexpected state after kill: {:?}",
            st
        );

        let removed = manager.remove(session.id).unwrap();
        assert_eq!(removed.state, SessionState::Closed);
        assert_eq!(manager.state(session.id), None);
    }

    #[test]
    fn metrics_and_session_limit() {
        let manager = TerminalSessionManager::with_limits(
            LocalProcessBackend::new(),
            ManagerLimits {
                max_sessions: 2,
                max_ptys: 1,
                max_run_output_bytes: 1024 * 1024,
                max_buffer_bytes: 64 * 1024,
            },
        );
        let s1 = manager.create(None).unwrap();
        let s2 = manager.create(None).unwrap();
        assert!(
            manager.create(None).is_err(),
            "3rd session should hit limit"
        );
        let snap = manager.metrics();
        assert_eq!(snap.sessions_created, 2);
        assert_eq!(snap.limit_rejections, 1);
        manager.remove(s1.id);
        manager.remove(s2.id);
        assert_eq!(manager.metrics().sessions_removed, 2);
    }

    #[test]
    fn concurrent_session_creation_cannot_exceed_limit() {
        use std::sync::{Arc, Barrier};
        use std::thread;

        let manager = Arc::new(TerminalSessionManager::with_limits(
            LocalProcessBackend::new(),
            ManagerLimits {
                max_sessions: 1,
                max_ptys: 1,
                max_run_output_bytes: 1024,
                max_buffer_bytes: 64 * 1024,
            },
        ));
        let barrier = Arc::new(Barrier::new(8));
        let mut workers = Vec::new();
        for _ in 0..8 {
            let manager = Arc::clone(&manager);
            let barrier = Arc::clone(&barrier);
            workers.push(thread::spawn(move || {
                barrier.wait();
                manager.create(None).is_ok()
            }));
        }
        let successes = workers
            .into_iter()
            .map(|worker| worker.join().expect("worker panicked"))
            .filter(|success| *success)
            .count();
        assert_eq!(successes, 1, "max_sessions must be enforced atomically");
    }

    #[test]
    fn structured_limit_error() {
        let manager = TerminalSessionManager::with_limits(
            LocalProcessBackend::new(),
            ManagerLimits {
                max_sessions: 1,
                max_ptys: 1,
                max_run_output_bytes: 1024,
                max_buffer_bytes: 64 * 1024,
            },
        );
        let _s = manager.create(None).unwrap();
        let err = manager.create(None).unwrap_err();
        assert!(matches!(
            err,
            TerminalError::LimitExceeded {
                kind: LimitKind::Sessions,
                limit: 1
            }
        ));
    }

    #[test]
    fn session_id_display() {
        let id = SessionId::from(42);
        assert_eq!(id.as_u64(), 42);
        assert_eq!(id.to_string(), "42");
    }
}
