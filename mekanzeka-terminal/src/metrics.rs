//! Lightweight process-local metrics for the terminal layer.
//!
//! Zero external dependencies. Counters are relaxed atomics suitable for
//! diagnostics and agent telemetry, not for billing-grade accounting.

use std::sync::atomic::{AtomicU64, Ordering};

/// Snapshot of terminal-layer counters.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct TerminalMetricsSnapshot {
    pub sessions_created: u64,
    pub sessions_removed: u64,
    pub ptys_opened: u64,
    pub ptys_closed: u64,
    pub commands_executed: u64,
    pub shell_runs: u64,
    pub limit_rejections: u64,
    /// Number of times a session buffer dropped oldest data.
    pub buffer_truncations: u64,
    /// Aggregate bytes dropped from session buffers.
    pub buffer_dropped_bytes: u64,
}

/// Process-local metrics registry.
#[derive(Debug, Default)]
pub struct TerminalMetrics {
    sessions_created: AtomicU64,
    sessions_removed: AtomicU64,
    ptys_opened: AtomicU64,
    ptys_closed: AtomicU64,
    commands_executed: AtomicU64,
    shell_runs: AtomicU64,
    limit_rejections: AtomicU64,
    buffer_truncations: AtomicU64,
    buffer_dropped_bytes: AtomicU64,
}

impl TerminalMetrics {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn snapshot(&self) -> TerminalMetricsSnapshot {
        TerminalMetricsSnapshot {
            sessions_created: self.sessions_created.load(Ordering::Relaxed),
            sessions_removed: self.sessions_removed.load(Ordering::Relaxed),
            ptys_opened: self.ptys_opened.load(Ordering::Relaxed),
            ptys_closed: self.ptys_closed.load(Ordering::Relaxed),
            commands_executed: self.commands_executed.load(Ordering::Relaxed),
            shell_runs: self.shell_runs.load(Ordering::Relaxed),
            limit_rejections: self.limit_rejections.load(Ordering::Relaxed),
            buffer_truncations: self.buffer_truncations.load(Ordering::Relaxed),
            buffer_dropped_bytes: self.buffer_dropped_bytes.load(Ordering::Relaxed),
        }
    }

    pub(crate) fn inc_sessions_created(&self) {
        self.sessions_created.fetch_add(1, Ordering::Relaxed);
    }
    pub(crate) fn inc_sessions_removed(&self) {
        self.sessions_removed.fetch_add(1, Ordering::Relaxed);
    }
    pub(crate) fn inc_ptys_opened(&self) {
        self.ptys_opened.fetch_add(1, Ordering::Relaxed);
    }
    pub(crate) fn inc_ptys_closed(&self) {
        self.ptys_closed.fetch_add(1, Ordering::Relaxed);
    }
    pub(crate) fn inc_commands_executed(&self) {
        self.commands_executed.fetch_add(1, Ordering::Relaxed);
    }
    pub(crate) fn inc_shell_runs(&self) {
        self.shell_runs.fetch_add(1, Ordering::Relaxed);
    }
    pub(crate) fn inc_limit_rejections(&self) {
        self.limit_rejections.fetch_add(1, Ordering::Relaxed);
    }
    pub(crate) fn record_buffer_truncation(&self, dropped: u64) {
        self.buffer_truncations.fetch_add(1, Ordering::Relaxed);
        if dropped > 0 {
            self.buffer_dropped_bytes
                .fetch_add(dropped, Ordering::Relaxed);
        }
    }
}
