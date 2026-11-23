# MekanZeka

**Auditable AI coding agent for your phone, with a governed tool pipeline, a WASM sandbox runtime and a tamper-evident audit log.**

[![CI](https://github.com/me12-max/MekanZeka/actions/workflows/ci.yml/badge.svg)](https://github.com/me12-max/MekanZeka/actions/workflows/ci.yml)
[![Android APK](https://github.com/me12-max/MekanZeka/actions/workflows/build_apk.yml/badge.svg)](https://github.com/me12-max/MekanZeka/actions/workflows/build_apk.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
![Status: alpha](https://img.shields.io/badge/status-alpha-orange.svg)

English | [Türkçe](README.tr.md)

> **Status: v0.1, early preview (alpha).** MekanZeka is under active development and is not production-hardened.
> Read [Known limitations](#known-limitations) before you trust it with anything important.

## What is MekanZeka?

MekanZeka is a **governed agent runtime** plus an **Android-first Flutter app**. The AI model proposes actions; the code
decides. Every tool call goes through a fixed pipeline, **capability → risk → approval → audit**, and the model's output is
never a source of authority.

- **Rust core**: task queue and worker pool, WASM sandbox, persistence, security engine, AI providers, GitHub client,
  REST/WebSocket server and a `flutter_rust_bridge` adapter for the mobile app.
- **Flutter app**: workspace explorer and code editor, agent chat with plans and approvals, audit viewer, settings.

## Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/images/login.jpg" width="220" alt="Sign-in screen"><br><sub>Sign in, or continue as guest</sub></td>
    <td align="center"><img src="docs/images/editor.jpg" width="220" alt="Workspace code editor"><br><sub>Workspace and code editor</sub></td>
    <td align="center"><img src="docs/images/agent-chat.jpg" width="220" alt="Agent chat"><br><sub>Agent chat reading CI logs</sub></td>
    <td align="center"><img src="docs/images/approval.jpg" width="220" alt="High-risk approval"><br><sub>High-risk action waits for approval</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/capabilities.jpg" width="220" alt="Per-session capabilities"><br><sub>Per-session capabilities</sub></td>
    <td align="center"><img src="docs/images/audit.jpg" width="220" alt="Audit log with chain verification"><br><sub>Hash-chained audit log, verifiable</sub></td>
    <td align="center"><img src="docs/images/settings.jpg" width="220" alt="Settings"><br><sub>AI providers, GitHub, audit, backup</sub></td>
    <td align="center"><img src="docs/images/permission.jpg" width="220" alt="Capability disabled dialog"><br><sub>Disabled capability: ask, never bypass</sub></td>
  </tr>
</table>

## Features

- **Governed tool calls.** Each tool declares a required capability and a risk level. Unknown means *ask*; errors never
  loosen a restriction (fail-closed). High-risk actions pause the agent until you approve them.
- **Tamper-evident audit.** Every decision and result is written to a SHA-256 hash chain that you can verify in the app.
- **Safe workspace.** File tools are confined to the workspace (path confinement, TOCTOU-aware writes).
- **Terminal with guardrails.** Command policy (allow / ask / deny), resource limits and environment scrubbing.
- **GitHub integration.** Commit and PR flow with a write guard, secret scanning and rate limits; the agent can read
  Actions logs.
- **WASM sandbox.** Modules run under fuel, timeout and memory limits. `wasmtime` for server and desktop, `wasmi` for Android.
- **AI providers.** Anthropic, OpenAI, Gemini, Ollama and OpenAI-compatible endpoints. API keys are stored on the device and are not included in backups.
- **Server mode.** REST + WebSocket API with API-key and JWT authentication and role-based access control; Docker image included.
- **SDKs.** Python (`sdk/python`) and TypeScript (`sdk/typescript`).

## How a tool call is governed

```
Model output ─▶ assess_call (Deny > Allow > Ask) ─▶ Capability ─▶ Risk ─▶ Governor
                                                                             │
        approval dialog in the app ◀──────────── Ask ────────────────────────┘
                   │ approved
                   ▼
   invoke: re-validate ─▶ path confinement / guards ─▶ side effect ─▶ audit chain
```

Details: [`docs/MIMARI.md`](docs/MIMARI.md) (architecture) and [`docs/GUVENLIK_MODELI.md`](docs/GUVENLIK_MODELI.md) (threat model).

## Get the Android app

Download the APK from **[Releases](https://github.com/me12-max/MekanZeka/releases)**. Every release is signed with the same key
and ships a `SHA256SUMS` file, so a new version installs over the previous one.

- Pick the APK for your phone: **arm64-v8a** for most modern phones, `armeabi-v7a` for older 32-bit devices.
- Optional: verify the download with `sha256sum -c SHA256SUMS`.
- Allow "install from unknown sources" for your browser or file manager, then open the APK.
- **Guest mode** works out of the box. Google and GitHub sign-in are disabled in CI builds: they need build-time flags
  (`GOOGLE_SIGNIN_ENABLED=true` plus a Google Cloud OAuth client for `com.mekanzeka.app`, and `GITHUB_OAUTH_CLIENT_ID`).
  Sign-in only sets a local identity; see [Known limitations](#known-limitations).

## Run the server

Requirements: Rust 1.88 or newer.

```bash
export MEKANZEKA_API_KEYS="$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
cargo run --release                        # default backend: wasmtime
curl http://localhost:8080/health
```

On Android/Termux use the interpreter backend:
`cargo build --release --no-default-features --features backend-wasmi`.

| Variable | Purpose |
|---|---|
| `MEKANZEKA_ADDR` | Listen address (default `0.0.0.0:8080`) |
| `MEKANZEKA_DB_PATH` | Persistence file |
| `MEKANZEKA_API_KEYS` | Accepted API keys, sent as `X-Api-Key` |
| `MEKANZEKA_API_KEY_ROLE` | Role for API-key requests (an invalid value falls back to the least-privileged role) |
| `MEKANZEKA_ADMIN_KEY`, `MEKANZEKA_JWT_SECRET` | Token issuing via `POST /auth/token` (then `Authorization: Bearer`) |
| `MEKANZEKA_WORKERS`, `MEKANZEKA_MAX_CONCURRENT` | Worker pool size and concurrency limit |

Endpoints: `/health`, `/metrics`, `/dashboard`, `/tasks`, `/tasks/{id}`, `/tasks/{id}/cancel`, `/modules`, `/modules/{hash}`,
`/scripts`, `/agents`, `/workflows`, `/cluster/*`, `/auth/token`, `/ws`.

Docker: `docker compose up --build` (see [`docker-compose.yml`](docker-compose.yml)).

## Develop

```bash
cargo fmt --all -- --check
cargo clippy --all-targets -- -D warnings
cargo test --all-targets                                   # backend-wasmtime
cargo test --no-default-features --features backend-wasmi  # the backend shipped on Android

cd flutter_app && flutter pub get && flutter analyze lib && flutter test
```

CI uses Flutter 3.47.8 and NDK 27. More in [`docs/GELISTIRME_VE_CI.md`](docs/GELISTIRME_VE_CI.md).
End-to-end load test: `bash scripts/stress_run.sh` (starts its own server with throw-away keys).

## Performance

Numbers are a baseline for tracking change over time, not capacity claims.

**Criterion micro-benchmarks** (GitHub-hosted runner, 2026-11-02, [`docs/PERFORMANS.md`](docs/PERFORMANS.md)):

| Benchmark | Median |
|---|---|
| Task queue, push + pop of one task | 329 ns |
| Task queue, 1000 tasks | 284.9 µs |
| `scheduler/submit_100` | 12.9 µs (about 129 ns per task) |
| Backpressure acquire/release, uncontended | 32.1 ns |

**End-to-end stress run** on an Android phone (Termux, release build, `backend-wasmi`), `scripts/stress_run.sh`:

| Check | Result |
|---|---|
| Task submit latency, 200 sequential requests | p50 85 ms, p95 94 ms, p99 98 ms |
| Submit throughput, 1000 tasks in batches of 100 | about 51 tasks/s |
| 300 concurrent requests | 300 accepted, 0 rejected |
| Server memory (RSS) over 5 rounds of 100 tasks | 12.8 MB to 13.2 MB |
| Checks | 77 passed, 0 failed, 3 optional warnings |

Latency and throughput measure how fast the API **accepts** a task, including the load generator's `curl` start-up
cost; they are not WASM execution times.

## Quality

- 577 Flutter tests. Line coverage 29% overall and 36% for hand-written code (generated bridge, l10n and freezed files are
  reported separately).
- CI runs `rustfmt`, `clippy -D warnings`, tests on both WASM backends, `cargo audit` and `cargo deny`.

## Known limitations

- Terminal child processes have **no OS-level sandbox**. Approval and policy are the guard; the command policy is a deny-list,
  so safety comes from the default *ask*.
- Sign-in sets a **local identity**; there is no server-side verification. It is not an authentication boundary.
- The audit chain is verified over an in-memory window; deleting the newest events is only detected if you keep the head
  hash externally.
- Terminal support is validated on Linux and Android (Termux) only; Windows and macOS are not.
- The app UI is English by default with a Turkish option (Settings → Language); a part of the in-app text (audit labels, task and file
  screens) is still Turkish only. Most documentation under `docs/` is also Turkish.

The full list is in [`docs/GUVENLIK_MODELI.md`](docs/GUVENLIK_MODELI.md) §8.

## Documentation

| Document | Topic |
|---|---|
| [`docs/MIMARI.md`](docs/MIMARI.md) | Architecture, module map, layering rules |
| [`docs/GUVENLIK_MODELI.md`](docs/GUVENLIK_MODELI.md) | Threat model, layers, known limits |
| [`docs/TERMINAL.md`](docs/TERMINAL.md) | Terminal modes, policy, limits |
| [`docs/GITHUB.md`](docs/GITHUB.md) | Commit and PR flow, guard rules |
| [`docs/PERFORMANS.md`](docs/PERFORMANS.md) | Benchmark baseline |
| [`CHANGELOG.md`](CHANGELOG.md) | Release notes |

## Contributing

Issues and pull requests are welcome. See [`CONTRIBUTING.md`](CONTRIBUTING.md) for the workflow and the checks to run; a good
first contribution is moving the remaining Turkish-only UI text into the ARB files. Questions and ideas are welcome in
[Discussions](https://github.com/me12-max/MekanZeka/discussions). Contributions are licensed under Apache-2.0 (section 5 of the license).

## Security

Please report vulnerabilities **privately** (Security tab, "Report a vulnerability"), not as public issues. Details and scope:
[`SECURITY.md`](SECURITY.md).

## License

Licensed under the [Apache License 2.0](LICENSE); see [`NOTICE`](NOTICE). The Apache license does not grant rights to the
"MekanZeka" name or logo (section 6). Third-party dependencies keep their own licenses.
