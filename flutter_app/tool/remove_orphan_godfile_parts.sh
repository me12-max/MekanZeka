#!/usr/bin/env bash
# Run from repo root (or flutter_app/)
set -euo pipefail
ROOT="${1:-flutter_app}"
rm -f \
  "$ROOT/lib/application/application_workspace.dart" \
  "$ROOT/lib/application/application_problems.dart" \
  "$ROOT/lib/application/application_files.dart" \
  "$ROOT/lib/application/application_restore.dart" \
  "$ROOT/lib/application/services/frb_agent_service_poll.dart" \
  "$ROOT/lib/application/services/frb_agent_service_actions.dart"
echo "Orphan class-body part files removed (if present)."
