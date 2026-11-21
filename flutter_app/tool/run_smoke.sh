#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
# MekanZeka — critical-path smoke suite (no device / no FRB required)
#
#   bash tool/run_smoke.sh
#
# Exit 0 only if all smoke tests pass.
# ─────────────────────────────────────────────────────────────
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "🔥 Critical path smoke — test/smoke"
flutter test test/smoke test/terminal_policy_test.dart test/task_state_test.dart \
  test/agent_wasm_attachments_test.dart

echo "✅ Smoke suite OK"
