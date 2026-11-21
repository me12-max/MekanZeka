# Changelog

## 0.9.5 — PTY resource limits

### Added
- `PtyLimits::max_cpu_time` / `max_address_space_bytes`: OS-enforced `RLIMIT_CPU` / `RLIMIT_AS` for the PTY child (Linux/Android), applied with `prlimit(pid)` right after spawn because `portable-pty` exposes no pre-exec hook. Descendants inherit the limits.
- Requested PTY limits on unsupported platforms fail fast with `TerminalError::Unsupported` before any PTY is allocated; limits are never silently ignored. If applying a limit fails after spawn, the child's process group is terminated.
- `tests/version_sync.rs`: README title, `lib.rs` header and top CHANGELOG entry must match `CARGO_PKG_VERSION`.

### Added (manager)
- `TerminalSessionManager::with_configured_limits(backend, ManagerLimits, PtyLimits)` so hosts can set admission/buffer and per-PTY limits together.

### Limitations
- The limit is applied to an already-running shell: an `RLIMIT_AS` below the child's existing mappings (Android/Termux processes often map several GiB) makes it unable to `fork`/`mmap`. Choose values well above the shell's baseline (the regression test uses 16 GiB).
- Small window between spawn and `prlimit`; CPU time is cumulative and `RLIMIT_AS` only constrains future mappings, so the limits still bind all later work. Not a substitute for cgroups / Windows Job Objects (still unimplemented). `RLIMIT_AS` is not an RSS quota.

### Validation
- Source-only; run `cargo test` and `cargo clippy --all-targets -- -D warnings` on Termux/CI.

## 0.9.4 — Android address-space test portability

- Increased the regression-test RLIMIT_AS to 8 GiB so Android/Termux processes with larger virtual address mappings can start reliably.
- Made `/proc/self/limits` matching whitespace-tolerant.
- Parse and assert the reported soft and hard limits separately, with clearer diagnostics.
- Production resource-limit behavior is unchanged.

## 0.9.3 — address-space regression test portability

### Fixed
- Corrected the Linux/Android `RLIMIT_AS` regression test. A one-byte address-space limit can prevent `exec` on some kernels but still allow a small shell to start on others. The test now uses a 512 MiB limit and verifies the child's actual soft and hard values through `/proc/self/limits`.
- No resource-limit enforcement behavior was weakened or changed; this corrects the test's platform assumption.

### Validation
- Run `cargo test` and `cargo clippy --all-targets -- -D warnings` on Termux. The source package has not been compiled in this environment.

## 0.9.2 — host resource controls and admission hardening

### Added
- Optional Unix `RLIMIT_CPU` enforcement for one-shot child processes; each descendant inherits the same per-process limit (not an aggregate process-tree budget), rounded up to whole seconds.
- Optional Linux/Android `RLIMIT_AS` virtual-address-space limit. This is explicitly not a resident-RAM quota. Unsupported platforms reject requested limits.
- Manager-wide atomic PTY session admission cap (default 16); cloned managers share the same quota and RAII permits are released when sessions drop. A configured zero means unlimited, matching `ManagerLimits` semantics.
- Output-limit monitoring during process execution; exceeding stdout/stderr budgets terminates the process tree immediately, even without a wall-clock timeout.

### Tests added
- Output-limit termination without a configured timeout.
- OS-enforced CPU-time termination on Linux/Android.
- Address-space limit applied before exec on Linux/Android.
- PTY manager session cap shared across clones and released on session drop.
- Unlimited PTY admission does not decrement an unreserved counter.

### Explicit limitations
- `RLIMIT_AS` limits virtual address space, not resident memory (RSS).
- These OS limits apply to one-shot `LocalProcessBackend` execution. The current `portable-pty` spawn path does not expose a safe pre-exec resource-limit hook, so interactive PTY child CPU/RAM limits remain unimplemented.
- PTY concurrency and output/runtime limits reduce aggregate resource exposure but are not a substitute for cgroups or Windows Job Objects.

### Validation status
- Source changes prepared. Run `cargo test` and `cargo clippy --all-targets -- -D warnings` on Termux before accepting this release.


### Fixed
- Derived `Default` for `PtySessionManager` instead of maintaining an equivalent manual implementation.
- Collapsed the PTY watchdog timeout condition to satisfy strict Clippy checks without changing its behavior.

### Validation
- Source-level fixes only; run `cargo test` and `cargo clippy --all-targets -- -D warnings` on the target environment before release.

## 0.9.0 — PTY lifecycle and resource hardening

### Added
- `PtyLimits` with a default 16 MiB total PTY output budget and a four-hour wall-clock session lifetime.
- PTY reader terminates the PTY process group when the configured output budget is reached.
- A watchdog terminates PTY processes that exceed the configured wall-clock lifetime; it exits promptly when the child exits.
- Unix PTY termination targets the dedicated PTY process group, not only the direct child; portable direct-child termination remains the non-Unix fallback.
- PTY dimensions are validated (1..=500 rows and columns) before allocating a PTY.
- Spawn-thread failures trigger best-effort process cleanup.

### Explicit platform limitation
- CPU-time and resident-memory quotas are not claimed by this portable-pty backend. They require OS-level host enforcement (for example, cgroups where available or Windows Job Objects). These remain a separate integration task.

### Tests added
- PTY output budget terminates a chatty process.
- PTY group termination kills same-session descendants.
- PTY wall-clock runtime limit terminates a long-running process.
- Invalid PTY dimensions are rejected.

# Changelog

## 0.8.9 — process isolation hardening

- Unix one-shot commands now start in a dedicated process group.
- Timeout cleanup terminates the process group, including spawned descendants, before reaping the direct child.
- Added a regression test for timeout cleanup of a shell-spawned child process.
- Removed a Clippy `needless_return` warning in default shell selection.

Limitations: Windows Job Object cleanup, PTY process-tree containment, OS-enforced CPU/RAM quotas, and race-free filesystem confinement remain separate follow-up work.

## 0.8.8 — 2026-10-30

Security hardening pass (source changes; runtime validation pending).

### Fixed
- Agent-facing OpenShell now rejects control characters (including embedded newlines) and shell grammar characters including quoting, escaping, expansions and globbing. Structured `Execute` remains the preferred path.
- Session capacity check and insertion now occur under one mutex critical section, preventing concurrent session creation from exceeding `max_sessions`.
- PTY capacity check, spawn and registration now share one critical section, preventing concurrent PTY opens from exceeding `max_ptys` or racing duplicate attachment.
- Default interactive shell no longer trusts the inherited `SHELL` environment variable; fixed platform defaults are selected instead.

### Tests added
- OpenShell rejects newline, variable/command expansion, quotes, escapes and globbing.
- Concurrent session creation cannot exceed the configured session limit.

### Not yet addressed / release gate
- Process-tree termination on timeout (direct-child kill is not sufficient).
- OS-enforced workspace confinement and symlink/TOCTOU closure.
- CPU and memory quotas for child processes and PTYs.
- Runtime/compile/test validation on supported target platforms.


## 0.8.7 — 2026-10-29

OpenShell → audit trail (`terminal.shell`).

### Integration (`user_terminal`)
- `shell_open` / `shell_run` / `shell_close` / `shell_run_once` with `AuditLog`
- tool_name = `terminal.shell` (vs Execute `terminal`)
- Deny / meta → GovernorDecision; Ask without confirm → no ToolInvoked (same as `run`)
- Mobile OpenShell deny also audited

0.8.6 — 2026-10-29

OpenShell defense-in-depth (still weaker than Execute).

### Integration
- `assess_shell_line`: policy + path confinement on approximated argv
- Agent OpenShell path **rejects** shell meta (`&&`, `|`, `;`, backticks, redirects)
- `shell_run` / `shell_run_once` take `confirmed` for Ask verdicts
- Docs: Execute remains the safe default; OpenShell is gated power

0.8.5 — 2026-10-29

Integration OpenShell phase (desktop-only).

### Integration (`mekanzeka-integration`)
- `TerminalAgentTool::shell_open` / `shell_run` / `shell_close` / `shell_run_once`
- Gated by `supports_interactive()` — mobile returns clear error
- `AgentTool::invoke` unchanged (one-shot Execute, no shell meta)

### Notes
- Crate already exposed `OpenShell` / `RunUntilIdle`; this release wires the host adapter.

0.8.4 — 2026-10-29

Polish: buffer diagnostics + integration surface gating.

### Added
- `BufferStats` / `SessionOutputBuffer::stats` / `TerminalSessionManager::buffer_stats`
- Integration: `TerminalAgentTool::surface`, `supports_interactive`

### Fixed
- `dead_code` warnings on buffer helper methods

0.8.3 — 2026-10-29

Declarative terminal surface for agents/UI (institutional capability discovery).

### Added
- `BuiltinInfo { name, summary }`
- `BuiltinBackend::catalog()`
- `ExecutionBackend::builtin_catalog()` (default empty)
- `TerminalSurface { capabilities, builtins }` with `allow_interactive` / `allow_execute` / `has_builtin`
- `TerminalSessionManager::surface` / `builtin_catalog`
- Tool `Describe` → `TerminalToolResponse::Surface`

### Design
- Agents and UI gate actions on `TerminalSurface`, not on trial-and-error or `help` text.
- Mobile remains constrained: no PTY, execute allowlisted builtins (git via host registration).

## 0.8.2 — 2026-10-29

Mobile = constrained terminal (git via builtins).

### Added
- `TerminalCapabilities.builtins`, `CONSTRAINED`, helpers (`is_constrained`, …)

## 0.8.1 — 2026-10-28

Buffer / event hardening (`StateChanged`, `KindChanged`, `BufferTruncated`).

## 0.8.0 — 2026-10-28

Agent-ready: structured idle, cursor buffer, limits/metrics.
