# MekanZeka Terminal 0.9.5

Agent-facing process / PTY / constrained-builtin execution layer for MekanZeka.

## Platform split

| Target | Mode | Capabilities | Path |
|--------|------|--------------|------|
| **Desktop** | `Process` | `FULL` | `OpenShell` / `shell_run` + one-shot `Execute` |
| **Mobile** | `Embedded` | `CONSTRAINED` | `Execute` only (git builtins). No PTY |

## Desktop OpenShell flow

```text
shell_open → shell_run × N → shell_close
# or
shell_run_once("printf hi\n", …, confirmed)
```

Integration (`TerminalAgentTool`) gates these with `supports_interactive()`.

## Agent surface

```rust
let s = tool.surface();
if s.allow_interactive() { tool.shell_run_once(...) }
else if s.allow_execute() { tool.invoke(vec!["git".into(), "status".into()]) }
```

```bash
cargo test -p mekanzeka-terminal
```


## PTY resource limits (v0.9.0)

Interactive PTYs are created with a default total output budget of 16 MiB and a
four-hour wall-clock lifetime. The PTY manager can be configured explicitly:

```rust
use std::time::Duration;
use mekanzeka_terminal::{PtyLimits, PtySessionManager};

let limits = PtyLimits::default()
    .max_output_bytes(8 * 1024 * 1024)
    .max_runtime(Some(Duration::from_secs(30 * 60)));
let manager = PtySessionManager::with_limits(limits);
```

`PtyLimits` controls output volume and wall-clock lifetime. It does **not** claim
CPU-time or resident-memory quotas. Those require host-level enforcement such
as Linux/Android cgroups where available or Windows Job Objects. Unix PTY
termination targets the session process group; Windows currently falls back to
the portable direct-child killer until Job Object support is integrated.


## Host resource controls (v0.9.2)

One-shot process execution can request host-enforced limits on Unix:

```rust
use std::time::Duration;
use mekanzeka_terminal::{CommandBuilder, ExecutionLimits};

let command = CommandBuilder::new("some-command")?
    .limits(
        ExecutionLimits::default()
            .max_cpu_time(Some(Duration::from_secs(10)))
            .max_address_space_bytes(Some(512 * 1024 * 1024)),
    )
    .build();
```

`max_cpu_time` uses `RLIMIT_CPU` on Unix and is inherited by descendants.
`max_address_space_bytes` uses `RLIMIT_AS` on Linux/Android only. It limits
virtual address space, **not resident RAM (RSS)**. Unsupported platforms return
an explicit `Unsupported` error instead of silently ignoring requested limits.

PTY sessions now also have a manager-wide admission cap (default: 16 active
sessions; clones of a `PtySessionManager` share the same atomic quota. A cap of
zero means unlimited, consistent with `ManagerLimits`. This controls aggregate PTY concurrency but does not impose per-process CPU/RAM
quotas on interactive PTY children.

Output-limit violations in one-shot execution are monitored while the process
is running and terminate the process group immediately, even when no wall-clock
timeout was configured.
