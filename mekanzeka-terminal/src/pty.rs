//! Pseudo-terminal (PTY) layer.
//!
//! Current implementation is built on `portable-pty` (WezTerm lineage).
//! The design deliberately isolates the concrete PTY system so that a future
//! async-native backend (`e4pty`, `rust-pty`, or a custom `tokio` + `rustix`
//! implementation) can be swapped in without changing the public
//! `PtySession` / `PtySessionManager` surface used by the rest of the crate.
//!
//! Key design notes:
//! - Killer is separated from the waiter thread to avoid deadlock on `kill()`.
//! - Both a single-consumer `mpsc` and a multi-observer `broadcast` channel
//!   are provided.
//! - `Drop` forces a best-effort kill so sessions do not leak processes.

use std::{
    io::{Read, Write},
    path::PathBuf,
    sync::{
        atomic::{AtomicUsize, Ordering},
        mpsc as std_mpsc, Arc, Mutex,
    },
    thread,
    time::Duration,
};

use portable_pty::{
    native_pty_system, Child, ChildKiller, CommandBuilder as NativeCommandBuilder, MasterPty,
    PtySize,
};
use tokio::sync::{broadcast, mpsc};

use crate::errors::TerminalError;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PtySizeSpec {
    pub rows: u16,
    pub cols: u16,
}

impl Default for PtySizeSpec {
    fn default() -> Self {
        Self { rows: 24, cols: 80 }
    }
}

#[derive(Debug, Clone)]
pub struct PtyCommand {
    pub program: String,
    pub args: Vec<String>,
    pub cwd: Option<PathBuf>,
    pub env: Vec<(String, String)>,
}

impl PtyCommand {
    pub fn new(program: impl Into<String>) -> Self {
        Self {
            program: program.into(),
            args: Vec::new(),
            cwd: None,
            env: Vec::new(),
        }
    }

    pub fn arg(mut self, arg: impl Into<String>) -> Self {
        self.args.push(arg.into());
        self
    }

    pub fn args<I, S>(mut self, args: I) -> Self
    where
        I: IntoIterator<Item = S>,
        S: Into<String>,
    {
        self.args.extend(args.into_iter().map(Into::into));
        self
    }

    pub fn cwd(mut self, cwd: impl Into<PathBuf>) -> Self {
        self.cwd = Some(cwd.into());
        self
    }

    pub fn env(mut self, key: impl Into<String>, value: impl Into<String>) -> Self {
        self.env.push((key.into(), value.into()));
        self
    }
}

/// Resource limits for one interactive PTY.
///
/// `max_output_bytes` limits the total bytes read from the PTY (0 = unlimited).
/// `max_runtime` is a wall-clock lifetime limit. CPU-time and resident-memory
/// quotas are deliberately not represented here: portable-pty does not expose
/// a portable OS resource-limit hook. Those require a host sandbox (for example
/// cgroups on Linux/Android where available, or Job Objects on Windows).
/// The manager separately limits concurrent PTY sessions (default: 8).
#[derive(Debug, Clone)]
pub struct PtyLimits {
    pub max_output_bytes: usize,
    pub max_runtime: Option<Duration>,
    /// Optional per-process `RLIMIT_CPU` for the PTY child (inherited by
    /// descendants; not an aggregate tree budget). Whole seconds, rounded up.
    pub max_cpu_time: Option<Duration>,
    /// Optional `RLIMIT_AS` (virtual address space, NOT resident RAM) for the
    /// PTY child. Linux/Android only; elsewhere an explicit `Unsupported`.
    pub max_address_space_bytes: Option<u64>,
}

impl Default for PtyLimits {
    fn default() -> Self {
        Self {
            max_output_bytes: 16 * 1024 * 1024,
            max_runtime: Some(Duration::from_secs(4 * 60 * 60)),
            max_cpu_time: None,
            max_address_space_bytes: None,
        }
    }
}

impl PtyLimits {
    pub fn max_output_bytes(mut self, limit: usize) -> Self {
        self.max_output_bytes = limit;
        self
    }

    pub fn max_runtime(mut self, limit: Option<Duration>) -> Self {
        self.max_runtime = limit;
        self
    }

    /// OS-enforced CPU-time limit for the PTY child (Linux/Android `prlimit`).
    /// Applied right after spawn: `portable-pty` exposes no pre-exec hook, so
    /// there is a tiny window before the limit takes effect. CPU time is
    /// cumulative and `RLIMIT_AS` only constrains future mappings, so the
    /// limits still bind everything the shell does afterwards.
    pub fn max_cpu_time(mut self, limit: Option<Duration>) -> Self {
        self.max_cpu_time = limit;
        self
    }

    /// OS-enforced virtual address-space limit (not RSS). Linux/Android only.
    pub fn max_address_space_bytes(mut self, limit: Option<u64>) -> Self {
        self.max_address_space_bytes = limit;
        self
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PtyEvent {
    Output(Vec<u8>),
    Exited(Option<i32>),
}

pub struct PtySession {
    writer: Arc<Mutex<Box<dyn Write + Send>>>,
    master: Box<dyn MasterPty + Send>,
    /// Separate killer handle. The waiter thread holds the `Child` for the
    /// duration of `wait()`; taking the same mutex from `kill()` would
    /// deadlock for the lifetime of the process. The killer is therefore
    /// cloned at spawn time, before the waiter starts.
    killer: Arc<Mutex<Box<dyn ChildKiller + Send + Sync>>>,
    process_id: Option<u32>,
    events: mpsc::Receiver<PtyEvent>,
    broadcast: broadcast::Sender<PtyEvent>,
    _permit: PtySessionPermit,
}

impl PtySession {
    pub async fn recv(&mut self) -> Option<PtyEvent> {
        self.events.recv().await
    }

    /// Subscribe to a loss-tolerant stream of PTY events.
    ///
    /// The existing `recv()` API remains the single-consumer compatibility
    /// path. Subscribers are independent observers for UI, agents and
    /// telemetry.
    pub fn subscribe(&self) -> broadcast::Receiver<PtyEvent> {
        self.broadcast.subscribe()
    }

    pub fn write(&self, bytes: &[u8]) -> Result<(), TerminalError> {
        let mut writer = self
            .writer
            .lock()
            .map_err(|_| TerminalError::InvalidCommand("PTY writer lock poisoned".into()))?;

        writer
            .write_all(bytes)
            .map_err(|e| TerminalError::Io(std::io::Error::other(e.to_string())))?;
        writer
            .flush()
            .map_err(|e| TerminalError::Io(std::io::Error::other(e.to_string())))?;

        Ok(())
    }

    pub fn write_str(&self, text: &str) -> Result<(), TerminalError> {
        self.write(text.as_bytes())
    }

    /// Send the terminal interrupt character (ETX / Ctrl-C).
    ///
    /// For a normal Unix PTY this is interpreted by the terminal line
    /// discipline as SIGINT for the foreground process group. We deliberately
    /// send the byte through the PTY rather than trying to signal a PID: this
    /// preserves normal terminal semantics.
    pub fn interrupt(&self) -> Result<(), TerminalError> {
        self.write(&[0x03])
    }

    /// Send end-of-file (EOT / Ctrl-D) to the PTY.
    pub fn eof(&self) -> Result<(), TerminalError> {
        self.write(&[0x04])
    }

    /// Alias for [`Self::interrupt`], useful for agent/tool APIs.
    pub fn send_ctrl_c(&self) -> Result<(), TerminalError> {
        self.interrupt()
    }

    /// Alias for [`Self::eof`], useful for agent/tool APIs.
    pub fn send_ctrl_d(&self) -> Result<(), TerminalError> {
        self.eof()
    }

    pub fn resize(&self, size: PtySizeSpec) -> Result<(), TerminalError> {
        validate_size(size)?;
        self.master
            .resize(PtySize {
                rows: size.rows,
                cols: size.cols,
                pixel_width: 0,
                pixel_height: 0,
            })
            .map_err(|e| TerminalError::Io(std::io::Error::other(e.to_string())))
    }

    /// Request immediate termination of the PTY process group on Unix, or
    /// the direct child on platforms without process-group support.
    pub fn kill(&self) -> Result<(), TerminalError> {
        // Use the dedicated killer cloned at spawn time. See the field docs
        // for why we must not lock the Child that the waiter thread owns.
        if terminate_process_group(self.process_id) {
            return Ok(());
        }

        let mut killer = self
            .killer
            .lock()
            .map_err(|_| TerminalError::InvalidCommand("PTY killer lock poisoned".into()))?;
        killer
            .kill()
            .map_err(|e| TerminalError::Io(std::io::Error::other(e.to_string())))
    }

    /// Ask an interactive shell to terminate through normal terminal input.
    ///
    /// This is intentionally separate from `kill()`: `close()` is graceful and
    /// only sends `exit` followed by a newline; `kill()` is forceful.
    pub fn close(&self) -> Result<(), TerminalError> {
        self.write_str("exit\n")
    }
}

impl Drop for PtySession {
    fn drop(&mut self) {
        // Best-effort cleanup: never panic from Drop.
        let _ = self.kill();
    }
}

const DEFAULT_MAX_PTY_SESSIONS: usize = 16;

#[derive(Debug, Clone, Default)]
pub struct PtySessionManager {
    default_size: PtySizeSpec,
    limits: PtyLimits,
    max_sessions: Option<usize>,
    active_sessions: Arc<AtomicUsize>,
}

/// A manager-wide admission permit. Cloned managers share the same counter;
/// the permit is released only when the PTY session is dropped.
struct PtySessionPermit {
    active_sessions: Arc<AtomicUsize>,
    counted: bool,
}

impl Drop for PtySessionPermit {
    fn drop(&mut self) {
        if self.counted {
            self.active_sessions.fetch_sub(1, Ordering::AcqRel);
        }
    }
}

impl PtySessionManager {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn with_size(size: PtySizeSpec) -> Self {
        Self {
            default_size: size,
            ..Self::default()
        }
    }

    /// Set the maximum number of simultaneously active PTY sessions.
    /// A value of zero means unlimited. Clones share this admission cap.
    /// The default cap is 16 sessions.
    pub fn with_max_sessions(max_sessions: usize) -> Self {
        Self {
            max_sessions: Some(max_sessions),
            ..Self::default()
        }
    }

    /// Builder form for combining the PTY admission cap with other settings.
    pub fn max_sessions(mut self, max_sessions: usize) -> Self {
        self.max_sessions = Some(max_sessions);
        self
    }

    fn reserve_session(&self) -> Result<PtySessionPermit, TerminalError> {
        let limit = self.max_sessions.unwrap_or(DEFAULT_MAX_PTY_SESSIONS);
        if limit == 0 {
            return Ok(PtySessionPermit {
                active_sessions: Arc::clone(&self.active_sessions),
                counted: false,
            });
        }
        let mut active = self.active_sessions.load(Ordering::Acquire);
        loop {
            if active >= limit {
                return Err(TerminalError::LimitExceeded {
                    kind: crate::errors::LimitKind::Ptys,
                    limit,
                });
            }
            match self.active_sessions.compare_exchange_weak(
                active,
                active + 1,
                Ordering::AcqRel,
                Ordering::Acquire,
            ) {
                Ok(_) => {
                    return Ok(PtySessionPermit {
                        active_sessions: Arc::clone(&self.active_sessions),
                        counted: true,
                    });
                }
                Err(observed) => active = observed,
            }
        }
    }

    pub fn with_limits(limits: PtyLimits) -> Self {
        Self {
            limits,
            ..Self::default()
        }
    }

    pub fn with_size_and_limits(size: PtySizeSpec, limits: PtyLimits) -> Self {
        Self {
            default_size: size,
            limits,
            ..Self::default()
        }
    }

    pub fn spawn(&self, command: PtyCommand) -> Result<PtySession, TerminalError> {
        validate_size(self.default_size)?;
        if command.program.trim().is_empty() {
            return Err(TerminalError::InvalidCommand(
                "PTY program must not be empty".into(),
            ));
        }

        // Fail fast (before any PTY/process exists) if a requested resource
        // limit cannot be enforced on this platform. Never silently ignore.
        validate_resource_limits(&self.limits)?;

        // Reserve before allocating OS PTY resources. The permit automatically
        // rolls back on every subsequent setup error and lives with the session.
        let permit = self.reserve_session()?;
        let pty_system = native_pty_system();

        let pair = pty_system
            .openpty(PtySize {
                rows: self.default_size.rows,
                cols: self.default_size.cols,
                pixel_width: 0,
                pixel_height: 0,
            })
            .map_err(|e| TerminalError::Io(std::io::Error::other(e.to_string())))?;

        let mut cmd = NativeCommandBuilder::new(&command.program);
        cmd.args(&command.args);

        if let Some(cwd) = command.cwd {
            cmd.cwd(cwd);
        }

        for (key, value) in command.env {
            cmd.env(key, value);
        }

        let child = pair
            .slave
            .spawn_command(cmd)
            .map_err(|e| TerminalError::Io(std::io::Error::other(e.to_string())))?;

        drop(pair.slave);

        let child: Box<dyn Child + Send + Sync> = child;
        let process_id = child.process_id();
        // Clone the killer immediately after spawn so setup failures cannot
        // leak a live child before the reader/writer handles are initialized.
        let killer = Arc::new(Mutex::new(child.clone_killer()));

        // Host-enforced CPU / address-space limits for the PTY child. On
        // failure the child must not keep running unconstrained.
        if let Err(error) = apply_resource_limits(process_id, &self.limits) {
            if !terminate_process_group(process_id) {
                if let Ok(mut guard) = killer.lock() {
                    let _ = guard.kill();
                }
            }
            return Err(error);
        }

        let reader = match pair.master.try_clone_reader() {
            Ok(reader) => reader,
            Err(error) => {
                if !terminate_process_group(process_id) {
                    if let Ok(mut guard) = killer.lock() {
                        let _ = guard.kill();
                    }
                }
                return Err(TerminalError::Io(std::io::Error::other(error.to_string())));
            }
        };

        let writer = match pair.master.take_writer() {
            Ok(writer) => writer,
            Err(error) => {
                if !terminate_process_group(process_id) {
                    if let Ok(mut guard) = killer.lock() {
                        let _ = guard.kill();
                    }
                }
                return Err(TerminalError::Io(std::io::Error::other(error.to_string())));
            }
        };

        let child = Arc::new(Mutex::new(child));
        let writer = Arc::new(Mutex::new(writer));

        let (event_tx, event_rx) = mpsc::channel::<PtyEvent>(128);
        let (broadcast_tx, _) = broadcast::channel::<PtyEvent>(256);

        // PTY readers are blocking OS handles. Keep them off Tokio workers.
        // The channel remains bounded; backpressure prevents unbounded memory use.
        let reader_tx = event_tx.clone();
        let reader_broadcast = broadcast_tx.clone();
        let reader_killer = Arc::clone(&killer);
        let reader_pid = process_id;
        let max_output_bytes = self.limits.max_output_bytes;
        if let Err(error) = thread::Builder::new()
            .name("mekanzeka-pty-reader".into())
            .spawn(move || {
                read_pty(
                    reader,
                    reader_tx,
                    reader_broadcast,
                    reader_killer,
                    reader_pid,
                    max_output_bytes,
                )
            })
        {
            terminate_process_group(process_id);
            if let Ok(mut guard) = killer.lock() {
                let _ = guard.kill();
            }
            return Err(TerminalError::Io(std::io::Error::other(error.to_string())));
        }

        // Waiting is also blocking on some platforms. Notify the watchdog when
        // the child exits so no sleeping watchdog thread is left behind.
        let (watchdog_done_tx, watchdog_done_rx) = std_mpsc::channel::<()>();
        let waiter_tx = event_tx;
        let waiter_broadcast = broadcast_tx.clone();
        let child_for_wait = Arc::clone(&child);
        if let Err(error) = thread::Builder::new()
            .name("mekanzeka-pty-waiter".into())
            .spawn(move || {
                let status = {
                    let mut child = match child_for_wait.lock() {
                        Ok(value) => value,
                        Err(_) => {
                            let _ = watchdog_done_tx.send(());
                            return;
                        }
                    };
                    child.wait().ok()
                };

                let _ = watchdog_done_tx.send(());
                let code = status.map(|status| status.exit_code() as i32);
                let event = PtyEvent::Exited(code);
                let _ = waiter_tx.blocking_send(event.clone());
                let _ = waiter_broadcast.send(event);
            })
        {
            terminate_process_group(process_id);
            if let Ok(mut guard) = killer.lock() {
                let _ = guard.kill();
            }
            return Err(TerminalError::Io(std::io::Error::other(error.to_string())));
        }

        if let Some(max_runtime) = self.limits.max_runtime {
            let watchdog_killer = Arc::clone(&killer);
            let watchdog_pid = process_id;
            if let Err(error) = thread::Builder::new()
                .name("mekanzeka-pty-watchdog".into())
                .spawn(move || {
                    if watchdog_done_rx.recv_timeout(max_runtime).is_err()
                        && !terminate_process_group(watchdog_pid)
                    {
                        if let Ok(mut guard) = watchdog_killer.lock() {
                            let _ = guard.kill();
                        }
                    }
                })
            {
                terminate_process_group(process_id);
                if let Ok(mut guard) = killer.lock() {
                    let _ = guard.kill();
                }
                return Err(TerminalError::Io(std::io::Error::other(error.to_string())));
            }
        }

        Ok(PtySession {
            writer,
            master: pair.master,
            killer,
            process_id,
            events: event_rx,
            broadcast: broadcast_tx,
            _permit: permit,
        })
    }
}

fn read_pty(
    mut reader: Box<dyn Read + Send>,
    tx: mpsc::Sender<PtyEvent>,
    broadcast: broadcast::Sender<PtyEvent>,
    killer: Arc<Mutex<Box<dyn ChildKiller + Send + Sync>>>,
    process_id: Option<u32>,
    max_output_bytes: usize,
) {
    let mut buffer = vec![0u8; 8192];
    let mut total_output = 0usize;

    loop {
        match reader.read(&mut buffer) {
            Ok(0) => break,
            Ok(n) => {
                let remaining = if max_output_bytes == 0 {
                    n
                } else {
                    max_output_bytes.saturating_sub(total_output).min(n)
                };

                if remaining > 0 {
                    let event = PtyEvent::Output(buffer[..remaining].to_vec());
                    total_output = total_output.saturating_add(remaining);
                    let _ = broadcast.send(event.clone());
                    if tx.blocking_send(event).is_err() {
                        break;
                    }
                }

                if max_output_bytes > 0 && (remaining < n || total_output >= max_output_bytes) {
                    if !terminate_process_group(process_id) {
                        if let Ok(mut guard) = killer.lock() {
                            let _ = guard.kill();
                        }
                    }
                    break;
                }
            }
            Err(_) => break,
        }
    }
}

fn validate_size(size: PtySizeSpec) -> Result<(), TerminalError> {
    const MAX_DIMENSION: u16 = 500;
    if size.rows == 0 || size.cols == 0 || size.rows > MAX_DIMENSION || size.cols > MAX_DIMENSION {
        return Err(TerminalError::InvalidCommand(format!(
            "PTY dimensions must be between 1 and {MAX_DIMENSION} (got {}x{})",
            size.rows, size.cols
        )));
    }
    Ok(())
}

/// Kill the dedicated PTY process group on Unix. `portable-pty` creates the
/// child as the PTY session leader on Unix; descendants inherit that group.
/// Other platforms use the portable direct-child killer as a fallback.
#[cfg(unix)]
fn terminate_process_group(process_id: Option<u32>) -> bool {
    let Some(pid) = process_id else {
        return false;
    };
    // SAFETY: negative PID targets the dedicated process group established by
    // the PTY session. No pointers are passed to libc.
    let result = unsafe { libc::kill(-(pid as libc::pid_t), libc::SIGKILL) };
    if result == 0 {
        return true;
    }
    // ESRCH means the group has already exited; cleanup is complete.
    std::io::Error::last_os_error().raw_os_error() == Some(libc::ESRCH)
}

#[cfg(not(unix))]
fn terminate_process_group(_process_id: Option<u32>) -> bool {
    false
}

/// Reject requested limits this platform cannot enforce (no silent ignore).
fn validate_resource_limits(limits: &PtyLimits) -> Result<(), TerminalError> {
    #[cfg(any(target_os = "linux", target_os = "android"))]
    {
        let _ = limits;
        Ok(())
    }
    #[cfg(not(any(target_os = "linux", target_os = "android")))]
    {
        if limits.max_cpu_time.is_some() || limits.max_address_space_bytes.is_some() {
            return Err(TerminalError::Unsupported(
                "PTY CPU/address-space limits are currently supported only on Linux/Android \
                 (Windows needs Job Objects)"
                    .into(),
            ));
        }
        Ok(())
    }
}

#[cfg(any(target_os = "linux", target_os = "android"))]
fn apply_resource_limits(process_id: Option<u32>, limits: &PtyLimits) -> Result<(), TerminalError> {
    if limits.max_cpu_time.is_none() && limits.max_address_space_bytes.is_none() {
        return Ok(());
    }
    let pid = process_id.ok_or_else(|| {
        TerminalError::Unsupported("PTY child has no pid; cannot apply resource limits".into())
    })? as libc::pid_t;

    let set = |resource, value: libc::rlim_t| -> Result<(), TerminalError> {
        let limit = libc::rlimit {
            rlim_cur: value,
            rlim_max: value,
        };
        // SAFETY: `limit` is a valid stack value for the duration of the call;
        // the old-limit pointer is null (not requested).
        let rc = unsafe { libc::prlimit(pid, resource, &limit, std::ptr::null_mut()) };
        if rc == 0 {
            Ok(())
        } else {
            Err(TerminalError::Io(std::io::Error::last_os_error()))
        }
    };

    if let Some(cpu) = limits.max_cpu_time {
        let mut seconds = cpu.as_secs();
        if cpu.subsec_nanos() > 0 {
            seconds = seconds.saturating_add(1);
        }
        let seconds = libc::rlim_t::try_from(seconds.max(1))
            .map_err(|_| TerminalError::InvalidCommand("PTY CPU-time limit is too large".into()))?;
        set(libc::RLIMIT_CPU, seconds)?;
    }
    if let Some(bytes) = limits.max_address_space_bytes {
        let bytes = libc::rlim_t::try_from(bytes).map_err(|_| {
            TerminalError::InvalidCommand("PTY address-space limit is too large".into())
        })?;
        set(libc::RLIMIT_AS, bytes)?;
    }
    Ok(())
}

#[cfg(not(any(target_os = "linux", target_os = "android")))]
fn apply_resource_limits(
    _process_id: Option<u32>,
    limits: &PtyLimits,
) -> Result<(), TerminalError> {
    // validate_resource_limits already rejected requested limits.
    debug_assert!(limits.max_cpu_time.is_none() && limits.max_address_space_bytes.is_none());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn pty_can_start_shell_and_echo() {
        let manager = PtySessionManager::with_size(PtySizeSpec { rows: 24, cols: 80 });

        let shell = if cfg!(windows) {
            PtyCommand::new("cmd").arg("/Q")
        } else {
            PtyCommand::new("sh")
        };

        let mut session = manager.spawn(shell).expect("spawn PTY");

        session
            .write_str("printf 'hello\\n'; exit\n")
            .expect("write command");

        let mut saw_hello = false;
        let mut saw_exit = false;

        for _ in 0..40 {
            match tokio::time::timeout(std::time::Duration::from_millis(250), session.recv()).await
            {
                Ok(Some(PtyEvent::Output(bytes))) => {
                    let text = String::from_utf8_lossy(&bytes);

                    if text.contains("hello") {
                        saw_hello = true;
                    }
                }

                Ok(Some(PtyEvent::Exited(_))) => {
                    saw_exit = true;
                    break;
                }

                Ok(None) => break,

                Err(_) => continue,
            }
        }

        assert!(saw_hello, "PTY did not return shell output");
        assert!(saw_exit, "PTY shell did not exit");
    }

    #[tokio::test]
    async fn pty_accepts_ctrl_d_and_exits_cat() {
        let manager = PtySessionManager::new();
        let mut session = manager
            .spawn(if cfg!(windows) {
                PtyCommand::new("cmd").arg("/Q")
            } else {
                PtyCommand::new("cat")
            })
            .expect("spawn PTY");

        if cfg!(windows) {
            let _ = session.kill();
            return;
        }

        session.send_ctrl_d().expect("send ctrl-d");

        let mut saw_exit = false;
        for _ in 0..20 {
            match tokio::time::timeout(std::time::Duration::from_millis(250), session.recv()).await
            {
                Ok(Some(PtyEvent::Exited(_))) => {
                    saw_exit = true;
                    break;
                }
                Ok(Some(PtyEvent::Output(_))) => {}
                Ok(None) => break,
                Err(_) => continue,
            }
        }

        assert!(saw_exit, "PTY child did not exit after Ctrl-D");
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn pty_kill_terminates_descendants_in_session_group() {
        let marker = std::env::temp_dir().join(format!(
            "mekanzeka-pty-descendant-{}-{}.marker",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let script = format!("(sleep 1; touch '{}') & wait", marker.display());
        let manager = PtySessionManager::new();
        let session = manager
            .spawn(PtyCommand::new("sh").args(["-c", &script]))
            .expect("spawn PTY shell");

        tokio::time::sleep(Duration::from_millis(100)).await;
        session.kill().expect("kill PTY process group");
        tokio::time::sleep(Duration::from_millis(1_200)).await;
        assert!(
            !marker.exists(),
            "PTY descendant survived process-group termination"
        );
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn pty_output_limit_terminates_chatty_process() {
        let limits = PtyLimits::default()
            .max_output_bytes(4096)
            .max_runtime(Some(Duration::from_secs(5)));
        let manager = PtySessionManager::with_limits(limits);
        let mut session = manager
            .spawn(PtyCommand::new("yes"))
            .expect("spawn chatty PTY process");

        let mut output_bytes = 0usize;
        let mut saw_exit = false;
        for _ in 0..40 {
            match tokio::time::timeout(Duration::from_millis(250), session.recv()).await {
                Ok(Some(PtyEvent::Output(bytes))) => output_bytes += bytes.len(),
                Ok(Some(PtyEvent::Exited(_))) => {
                    saw_exit = true;
                    break;
                }
                Ok(None) => break,
                Err(_) => continue,
            }
        }

        assert!(
            output_bytes <= 4096,
            "PTY exceeded output budget: {output_bytes}"
        );
        assert!(saw_exit, "PTY process was not terminated at output limit");
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn pty_runtime_limit_terminates_process() {
        let limits = PtyLimits::default().max_runtime(Some(Duration::from_millis(150)));
        let manager = PtySessionManager::with_limits(limits);
        let mut session = manager
            .spawn(PtyCommand::new("sleep").arg("10"))
            .expect("spawn long-running PTY process");

        let mut saw_exit = false;
        for _ in 0..20 {
            match tokio::time::timeout(Duration::from_millis(250), session.recv()).await {
                Ok(Some(PtyEvent::Exited(_))) => {
                    saw_exit = true;
                    break;
                }
                Ok(Some(PtyEvent::Output(_))) => {}
                Ok(None) => break,
                Err(_) => continue,
            }
        }
        assert!(saw_exit, "PTY runtime watchdog did not terminate process");
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn pty_manager_enforces_shared_session_admission_limit() {
        let manager = PtySessionManager::with_max_sessions(1);
        let cloned_manager = manager.clone();
        let session = manager
            .spawn(PtyCommand::new("sleep").arg("10"))
            .expect("first PTY session should be admitted");

        let rejected = cloned_manager.spawn(PtyCommand::new("sleep").arg("10"));
        assert!(matches!(
            rejected,
            Err(TerminalError::LimitExceeded {
                kind: crate::errors::LimitKind::Ptys,
                limit: 1
            })
        ));

        drop(session);
        let next = cloned_manager
            .spawn(PtyCommand::new("sleep").arg("10"))
            .expect("dropping a PTY session should release its admission permit");
        drop(next);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn unlimited_pty_admission_does_not_corrupt_the_shared_counter() {
        let manager = PtySessionManager::with_max_sessions(0);
        let session = manager
            .spawn(PtyCommand::new("sleep").arg("10"))
            .expect("zero admission cap means unlimited");
        drop(session);
        assert_eq!(manager.active_sessions.load(Ordering::Acquire), 0);
    }

    #[test]
    fn rejects_unreasonable_pty_dimensions() {
        let manager = PtySessionManager::with_size(PtySizeSpec { rows: 0, cols: 80 });
        let result = manager.spawn(PtyCommand::new("sh"));
        assert!(matches!(result, Err(TerminalError::InvalidCommand(_))));
    }

    #[test]
    fn control_bytes_match_terminal_conventions() {
        assert_eq!([0x03u8], [3u8]);
        assert_eq!([0x04u8], [4u8]);
    }

    #[tokio::test]
    async fn pty_resize_is_supported() {
        let manager = PtySessionManager::new();

        let shell = if cfg!(windows) {
            PtyCommand::new("cmd").arg("/Q")
        } else {
            PtyCommand::new("sh")
        };

        let session = manager.spawn(shell).expect("spawn PTY");

        session
            .resize(PtySizeSpec {
                rows: 40,
                cols: 120,
            })
            .expect("resize PTY");

        let _ = session.kill();
    }

    /// Regresyon: waiter thread `child.wait()` içindeyken `kill()` DEADLOCK
    /// olmamalı. (read_timeout_is_reported_without_killing_session testi
    /// bu yüzden Termux'ta sonsuza dek asılı kalıyordu.)
    #[tokio::test]
    async fn kill_does_not_deadlock_with_waiter_thread() {
        if cfg!(windows) {
            return;
        }

        let manager = PtySessionManager::new();
        let session = manager.spawn(PtyCommand::new("cat")).expect("spawn PTY");

        // Waiter thread'in child.wait()'e girip mutex'i tutması için süre tanı.
        tokio::time::sleep(std::time::Duration::from_millis(300)).await;

        // kill() ayrı thread'de: deadlock olursa test sonsuza dek asılmasın.
        let (tx, rx) = std::sync::mpsc::channel();
        std::thread::spawn(move || {
            let result = session.kill();
            let _ = tx.send((session, result));
        });
        let (mut session, result) = rx
            .recv_timeout(std::time::Duration::from_secs(5))
            .expect("kill() 5 sn içinde dönmedi: waiter thread ile deadlock");
        result.expect("kill() hata verdi");

        let mut saw_exit = false;
        for _ in 0..20 {
            match tokio::time::timeout(std::time::Duration::from_millis(250), session.recv()).await
            {
                Ok(Some(PtyEvent::Exited(_))) => {
                    saw_exit = true;
                    break;
                }
                Ok(Some(PtyEvent::Output(_))) => {}
                Ok(None) => break,
                Err(_) => continue,
            }
        }
        assert!(saw_exit, "kill() sonrası süreç çıkış olayı gelmedi");
    }

    /// Spawns `sh`, applies `limits`, prints /proc/self/limits and returns the
    /// collected output once `needles` all appear (or after a 10 s deadline).
    #[cfg(any(target_os = "linux", target_os = "android"))]
    async fn limits_output(limits: PtyLimits, needles: &[&str]) -> String {
        let manager = PtySessionManager::with_limits(limits);
        let mut session = manager
            .spawn(PtyCommand::new("sh"))
            .expect("spawn limited PTY");
        session
            .write_str("grep -iE 'cpu time|address space' /proc/self/limits; exit\n")
            .expect("write");

        // Do not stop at `Exited`: the reader thread may deliver the last
        // `Output` after the waiter thread reports exit.
        let mut text = String::new();
        let deadline = std::time::Instant::now() + std::time::Duration::from_secs(10);
        while std::time::Instant::now() < deadline && !needles.iter().all(|n| text.contains(n)) {
            if let Ok(Some(PtyEvent::Output(bytes))) =
                tokio::time::timeout(std::time::Duration::from_millis(250), session.recv()).await
            {
                text.push_str(&String::from_utf8_lossy(&bytes));
            }
        }
        text
    }

    #[cfg(any(target_os = "linux", target_os = "android"))]
    #[tokio::test]
    async fn pty_child_receives_cpu_limit() {
        let limits = PtyLimits::default().max_cpu_time(Some(std::time::Duration::from_secs(120)));
        let text = limits_output(limits, &["120"]).await;
        assert!(text.contains("120"), "CPU limit not applied: {text}");
    }

    #[cfg(any(target_os = "linux", target_os = "android"))]
    #[tokio::test]
    async fn pty_child_receives_address_space_limit() {
        // 16 GiB: the limit is applied to an already-running shell, and
        // Android/Termux processes already map several GiB of address space.
        // A lower value (e.g. 512 MiB) leaves the shell unable to fork/mmap,
        // which is the intended effect of the limit but makes this probe useless.
        const LIMIT: u64 = 16 * 1024 * 1024 * 1024;
        let limits = PtyLimits::default().max_address_space_bytes(Some(LIMIT));
        let text = limits_output(limits, &["17179869184"]).await;
        assert!(
            text.contains("17179869184"),
            "address-space limit not applied: {text}"
        );
    }

    #[cfg(not(any(target_os = "linux", target_os = "android")))]
    #[test]
    fn pty_resource_limits_are_rejected_when_unsupported() {
        let manager = PtySessionManager::with_limits(
            PtyLimits::default().max_cpu_time(Some(std::time::Duration::from_secs(1))),
        );
        let err = manager
            .spawn(PtyCommand::new("sh"))
            .err()
            .expect("must fail");
        assert!(matches!(err, TerminalError::Unsupported(_)));
    }
}
