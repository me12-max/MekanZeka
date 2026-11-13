use std::time::Duration;

#[derive(Debug, Clone)]
pub struct ExecutionLimits {
    pub timeout: Option<Duration>,
    pub max_stdout_bytes: usize,
    pub max_stderr_bytes: usize,
    /// Optional per-process CPU-time limit, enforced by the host OS where supported.
    /// Unix `RLIMIT_CPU` has one-second granularity and rounds this value up.
    pub max_cpu_time: Option<Duration>,
    /// Optional virtual address-space limit (not a resident-RAM limit).
    /// Enforced with RLIMIT_AS on Linux/Android; unsupported elsewhere for now.
    pub max_address_space_bytes: Option<u64>,
}

impl Default for ExecutionLimits {
    fn default() -> Self {
        Self {
            timeout: Some(Duration::from_secs(120)),
            max_stdout_bytes: 4 * 1024 * 1024,
            max_stderr_bytes: 4 * 1024 * 1024,
            max_cpu_time: None,
            max_address_space_bytes: None,
        }
    }
}

impl ExecutionLimits {
    pub fn timeout(mut self, timeout: Duration) -> Self {
        self.timeout = Some(timeout);
        self
    }

    pub fn no_timeout(mut self) -> Self {
        self.timeout = None;
        self
    }

    pub fn max_output(mut self, stdout: usize, stderr: usize) -> Self {
        self.max_stdout_bytes = stdout;
        self.max_stderr_bytes = stderr;
        self
    }

    /// Apply an OS-enforced per-process CPU-time limit to the child process and
    /// descendants on Unix platforms that support `RLIMIT_CPU`. The limit is
    /// rounded up to whole seconds; it is not an aggregate process-tree budget.
    pub fn max_cpu_time(mut self, limit: Option<Duration>) -> Self {
        self.max_cpu_time = limit;
        self
    }

    /// Apply an OS-enforced virtual address-space limit on Linux/Android.
    /// This is not the same as a resident-memory (RSS) limit.
    pub fn max_address_space_bytes(mut self, limit: Option<u64>) -> Self {
        self.max_address_space_bytes = limit;
        self
    }
}
