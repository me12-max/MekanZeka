use std::time::Instant;

use tokio::io::AsyncReadExt;
use tokio::process::Command;

use crate::{
    BuiltinInfo, CommandSpec, ProcessOutput, ProcessResult, TerminalCapabilities, TerminalError,
};

// async_trait adds an extra #[must_use] on methods whose return type is already #[must_use].
#[allow(clippy::double_must_use)]
#[async_trait::async_trait]
pub trait ExecutionBackend: Send + Sync {
    /// Capabilities of this backend. Default: full (process + PTY).
    fn capabilities(&self) -> TerminalCapabilities {
        TerminalCapabilities::FULL
    }

    /// Structured builtin catalog. Empty for pure process backends.
    fn builtin_catalog(&self) -> Vec<BuiltinInfo> {
        Vec::new()
    }

    async fn execute(&self, command: CommandSpec) -> Result<ProcessResult, TerminalError>;
}

#[derive(Debug, Default, Clone, Copy)]
pub struct LocalProcessBackend;

impl LocalProcessBackend {
    pub fn new() -> Self {
        Self
    }
}

async fn read_bounded<R>(mut reader: R, limit: usize) -> Result<Vec<u8>, TerminalError>
where
    R: tokio::io::AsyncRead + Unpin,
{
    let mut output = Vec::with_capacity(limit.min(8192));
    let mut chunk = [0u8; 8192];
    loop {
        let n = reader.read(&mut chunk).await.map_err(TerminalError::Io)?;
        if n == 0 {
            break;
        }
        if output.len().saturating_add(n) > limit {
            return Err(TerminalError::OutputLimitExceeded(limit));
        }
        output.extend_from_slice(&chunk[..n]);
    }
    Ok(output)
}

/// Terminate the complete process group created for a one-shot command.
/// Unix process groups are established before spawn; other platforms fall
/// back to Tokio's direct-child termination until a native Job Object backend
/// is provided.
#[cfg(unix)]
fn kill_process_group(process_id: Option<u32>) -> bool {
    let Some(pid) = process_id else {
        return false;
    };
    // SAFETY: `kill` is called with a negative PID to target only the
    // dedicated process group created by `process_group(0)` above.
    // No pointers are passed and the call has no memory-safety effects.
    unsafe { libc::kill(-(pid as libc::pid_t), libc::SIGKILL) == 0 }
}

async fn terminate_process_tree(child: &mut tokio::process::Child, process_id: Option<u32>) {
    #[cfg(unix)]
    {
        if kill_process_group(process_id) {
            let _ = child.wait().await;
            return;
        }
    }
    #[cfg(not(unix))]
    let _ = process_id;

    // Portable fallback (also used if the process group has already exited).
    let _ = child.kill().await;
    let _ = child.wait().await;
}

/// Install host-enforced resource limits before `exec`. Limits are inherited
/// by descendants. Linux/Android can additionally constrain virtual address
/// space; this is deliberately not described as a resident-RAM quota.
#[cfg(unix)]
fn configure_os_resource_limits(
    command: &mut Command,
    limits: &crate::ExecutionLimits,
) -> Result<(), TerminalError> {
    use std::os::unix::process::CommandExt;

    let cpu_seconds = limits
        .max_cpu_time
        .map(|duration| {
            let seconds = duration
                .as_secs()
                .saturating_add(if duration.subsec_nanos() > 0 { 1 } else { 0 })
                .max(1);
            libc::rlim_t::try_from(seconds)
                .map_err(|_| TerminalError::InvalidCommand("CPU-time limit is too large".into()))
        })
        .transpose()?;

    #[cfg(any(target_os = "linux", target_os = "android"))]
    let address_space = limits
        .max_address_space_bytes
        .map(|bytes| {
            libc::rlim_t::try_from(bytes).map_err(|_| {
                TerminalError::InvalidCommand("address-space limit is too large".into())
            })
        })
        .transpose()?;

    #[cfg(not(any(target_os = "linux", target_os = "android")))]
    if limits.max_address_space_bytes.is_some() {
        return Err(TerminalError::Unsupported(
            "address-space limits are currently supported only on Linux/Android".into(),
        ));
    }

    #[cfg(any(target_os = "linux", target_os = "android"))]
    let has_resource_limits = cpu_seconds.is_some() || address_space.is_some();
    #[cfg(not(any(target_os = "linux", target_os = "android")))]
    let has_resource_limits = cpu_seconds.is_some();

    if !has_resource_limits {
        return Ok(());
    }

    // SAFETY: the pre-exec closure only calls setrlimit with stack-owned,
    // immutable values. It performs no allocation, locking, or Rust I/O.
    unsafe {
        command.as_std_mut().pre_exec(move || {
            if let Some(seconds) = cpu_seconds {
                let limit = libc::rlimit {
                    rlim_cur: seconds,
                    rlim_max: seconds,
                };
                if libc::setrlimit(libc::RLIMIT_CPU, &limit) != 0 {
                    return Err(std::io::Error::last_os_error());
                }
            }

            #[cfg(any(target_os = "linux", target_os = "android"))]
            if let Some(bytes) = address_space {
                let limit = libc::rlimit {
                    rlim_cur: bytes,
                    rlim_max: bytes,
                };
                if libc::setrlimit(libc::RLIMIT_AS, &limit) != 0 {
                    return Err(std::io::Error::last_os_error());
                }
            }

            Ok(())
        });
    }

    Ok(())
}

#[cfg(not(unix))]
fn configure_os_resource_limits(
    _command: &mut Command,
    limits: &crate::ExecutionLimits,
) -> Result<(), TerminalError> {
    if limits.max_cpu_time.is_some() || limits.max_address_space_bytes.is_some() {
        return Err(TerminalError::Unsupported(
            "OS-enforced CPU/address-space limits require a platform resource backend".into(),
        ));
    }
    Ok(())
}

#[async_trait::async_trait]
impl ExecutionBackend for LocalProcessBackend {
    async fn execute(&self, spec: CommandSpec) -> Result<ProcessResult, TerminalError> {
        spec.validate()?;

        let mut command = Command::new(&spec.program);
        command.args(&spec.args);
        // Give every one-shot command its own process group. On Unix, timeout
        // cleanup can then terminate descendants as well as the direct child.
        #[cfg(unix)]
        {
            use std::os::unix::process::CommandExt;
            command.as_std_mut().process_group(0);
        }
        configure_os_resource_limits(&mut command, &spec.limits)?;
        command.stdin(std::process::Stdio::null());
        command.stdout(std::process::Stdio::piped());
        command.stderr(std::process::Stdio::piped());
        if let Some(cwd) = &spec.cwd {
            command.current_dir(cwd);
        }
        spec.environment.apply(&mut command);

        let started = Instant::now();
        let mut child = command.spawn().map_err(TerminalError::Spawn)?;
        let process_id = child.id();
        let stdout = child
            .stdout
            .take()
            .ok_or_else(|| TerminalError::Io(std::io::Error::other("stdout pipe unavailable")))?;
        let stderr = child
            .stderr
            .take()
            .ok_or_else(|| TerminalError::Io(std::io::Error::other("stderr pipe unavailable")))?;

        let mut stdout_task = tokio::spawn(read_bounded(stdout, spec.limits.max_stdout_bytes));
        let mut stderr_task = tokio::spawn(read_bounded(stderr, spec.limits.max_stderr_bytes));
        let mut stdout_result = None;
        let mut stderr_result = None;
        let timeout = spec.limits.timeout;
        let timeout_sleep = async {
            match timeout {
                Some(duration) => tokio::time::sleep(duration).await,
                None => std::future::pending::<()>().await,
            }
        };
        tokio::pin!(timeout_sleep);
        let wait_result = loop {
            tokio::select! {
                result = child.wait() => break result.map_err(TerminalError::Io)?,
                result = &mut stdout_task, if stdout_result.is_none() => {
                    match result {
                        Ok(Ok(bytes)) => stdout_result = Some(bytes),
                        Ok(Err(error)) => {
                            terminate_process_tree(&mut child, process_id).await;
                            return Err(error);
                        }
                        Err(error) => {
                            terminate_process_tree(&mut child, process_id).await;
                            return Err(TerminalError::Io(std::io::Error::other(error)));
                        }
                    }
                }
                result = &mut stderr_task, if stderr_result.is_none() => {
                    match result {
                        Ok(Ok(bytes)) => stderr_result = Some(bytes),
                        Ok(Err(error)) => {
                            terminate_process_tree(&mut child, process_id).await;
                            return Err(error);
                        }
                        Err(error) => {
                            terminate_process_tree(&mut child, process_id).await;
                            return Err(TerminalError::Io(std::io::Error::other(error)));
                        }
                    }
                }
                _ = &mut timeout_sleep => {
                    let duration = timeout.expect("timeout branch only enabled for Some");
                    terminate_process_tree(&mut child, process_id).await;
                    return Err(TerminalError::Timeout(duration));
                }
            }
        };

        // A one-shot command must not leave background descendants behind
        // after its direct child exits. This also closes inherited pipe handles
        // so output-drain tasks cannot wait forever on an orphaned descendant.
        #[cfg(unix)]
        let _ = kill_process_group(process_id);

        let stdout = match stdout_result {
            Some(bytes) => bytes,
            None => stdout_task
                .await
                .map_err(|e| TerminalError::Io(std::io::Error::other(e)))??,
        };
        let stderr = match stderr_result {
            Some(bytes) => bytes,
            None => stderr_task
                .await
                .map_err(|e| TerminalError::Io(std::io::Error::other(e)))??,
        };

        Ok(ProcessResult {
            status: crate::ExitStatus::from_std(wait_result),
            output: ProcessOutput { stdout, stderr },
            duration: started.elapsed(),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{CommandBuilder, ExecutionLimits};
    use std::time::Duration;

    #[tokio::test]
    async fn captures_stdout_and_stderr() {
        let backend = LocalProcessBackend::new();
        let command = if cfg!(windows) {
            CommandBuilder::new("cmd")
                .unwrap()
                .args(["/C", "echo hello"])
                .build()
        } else {
            CommandBuilder::new("sh")
                .unwrap()
                .args(["-c", "printf hello; printf error >&2"])
                .build()
        };
        let result = backend.execute(command).await.unwrap();
        assert!(result.status.success());
        assert_eq!(result.output.stdout_string(), "hello");
        assert_eq!(result.output.stderr_string(), "error");
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn output_limit_terminates_process_even_without_wall_clock_timeout() {
        let backend = LocalProcessBackend::new();
        let command = CommandBuilder::new("yes")
            .unwrap()
            .limits(
                ExecutionLimits::default()
                    .no_timeout()
                    .max_output(4096, 4096),
            )
            .build();

        let result = tokio::time::timeout(Duration::from_secs(3), backend.execute(command))
            .await
            .expect("output limit did not stop the process promptly");
        assert!(matches!(
            result,
            Err(TerminalError::OutputLimitExceeded(4096))
        ));
    }

    #[cfg(any(target_os = "linux", target_os = "android"))]
    #[tokio::test]
    async fn cpu_time_limit_is_applied_by_the_host_os() {
        let backend = LocalProcessBackend::new();
        let command = CommandBuilder::new("sh")
            .unwrap()
            .args(["-c", "while :; do :; done"])
            .limits(
                ExecutionLimits::default()
                    .no_timeout()
                    .max_cpu_time(Some(Duration::from_secs(1))),
            )
            .build();

        let result = tokio::time::timeout(Duration::from_secs(5), backend.execute(command))
            .await
            .expect("OS CPU-time limit did not terminate the process")
            .expect("process execution should report its exit status");
        assert!(
            !result.status.success(),
            "CPU-bound child unexpectedly survived RLIMIT_CPU"
        );
    }

    #[cfg(any(target_os = "linux", target_os = "android"))]
    #[tokio::test]
    async fn address_space_limit_is_inherited_by_child_before_exec() {
        let backend = LocalProcessBackend::new();
        // Keep the limit generous enough for Android/Termux shells with larger
        // virtual mappings, while still verifying that RLIMIT_AS is inherited.
        // Do not rely on a fixed amount of whitespace in /proc/self/limits.
        const LIMIT_BYTES: u64 = 16 * 1024 * 1024 * 1024;
        // Read the kernel-provided limits file directly. Parsing it in a shell
        // script is not portable across Android's system shells (the shell may
        // reject the redirection/read loop even though RLIMIT_AS is correctly
        // inherited). `cat` reports its own limits, i.e. the limits active
        // after the child has been spawned with the pre-exec hook.
        let command = CommandBuilder::new("cat")
            .unwrap()
            .args(["/proc/self/limits"])
            .limits(ExecutionLimits::default().max_address_space_bytes(Some(LIMIT_BYTES)))
            .build();

        let result = backend
            .execute(command)
            .await
            .expect("child should start with a 8 GiB address-space limit");
        assert!(
            result.status.success(),
            "child failed while reporting its address-space limit: {}",
            result.output.stderr_string()
        );
        let reported = result.output.stdout_string();
        let address_space_line = reported
            .lines()
            .find(|line| line.trim_start().starts_with("Max address space"))
            .unwrap_or_else(|| panic!("child did not report RLIMIT_AS; stdout: {reported:?}"));
        let fields = address_space_line.split_whitespace().collect::<Vec<_>>();
        assert!(
            fields.len() >= 5,
            "child returned a malformed RLIMIT_AS line: {address_space_line:?}"
        );
        let expected = LIMIT_BYTES.to_string();
        assert_eq!(fields[3], expected, "child soft RLIMIT_AS differs");
        assert_eq!(fields[4], expected, "child hard RLIMIT_AS differs");
    }

    #[tokio::test]
    async fn timeout_terminates_process() {
        let backend = LocalProcessBackend::new();
        let command = if cfg!(windows) {
            CommandBuilder::new("ping")
                .unwrap()
                .args(["127.0.0.1", "-n", "5"])
                .build()
        } else {
            CommandBuilder::new("sh")
                .unwrap()
                .args(["-c", "sleep 5"])
                .limits(ExecutionLimits::default().timeout(Duration::from_millis(50)))
                .build()
        };
        let result = backend.execute(command).await;
        if cfg!(windows) {
            assert!(result.is_ok());
        } else {
            assert!(matches!(result, Err(TerminalError::Timeout(_))));
        }
    }
    #[cfg(unix)]
    #[tokio::test]
    async fn timeout_kills_descendants_in_process_group() {
        let backend = LocalProcessBackend::new();
        let marker = std::env::temp_dir().join(format!(
            "mekanzeka-terminal-descendant-{}-{}.marker",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let script = format!("(sleep 1; touch '{}') & wait", marker.display());
        let command = CommandBuilder::new("sh")
            .unwrap()
            .args(["-c", &script])
            .limits(ExecutionLimits::default().timeout(Duration::from_millis(100)))
            .build();

        let result = backend.execute(command).await;
        assert!(matches!(result, Err(TerminalError::Timeout(_))));
        tokio::time::sleep(Duration::from_millis(1_200)).await;
        assert!(
            !marker.exists(),
            "descendant survived process-group timeout cleanup"
        );
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn successful_command_does_not_leave_background_descendants() {
        let backend = LocalProcessBackend::new();
        let marker = std::env::temp_dir().join(format!(
            "mekanzeka-terminal-orphan-{}-{}.marker",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let script = format!(
            "(sleep 1; touch '{}') >/dev/null 2>&1 & exit 0",
            marker.display()
        );
        let command = CommandBuilder::new("sh")
            .unwrap()
            .args(["-c", &script])
            .build();

        let result = tokio::time::timeout(Duration::from_secs(3), backend.execute(command))
            .await
            .expect("one-shot command hung while draining inherited pipes");
        assert!(result.unwrap().status.success());
        tokio::time::sleep(Duration::from_millis(1_200)).await;
        assert!(
            !marker.exists(),
            "background descendant survived parent exit"
        );
    }
}
