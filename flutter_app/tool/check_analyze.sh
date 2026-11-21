#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────
# MekanZeka — analyzer gate (kademeli sıkılaştırma / "ratchet")
#
# Usage:
#   bash tool/check_analyze.sh
#   bash tool/check_analyze.sh lib test
#   MAX_INFOS=0 bash tool/check_analyze.sh
#
# Eşikler (ortam değişkeni ile ayarlanır):
#   error   → her zaman 0 olmalı                       (sabit)
#   warning → MAX_WARNINGS  (varsayılan 0)
#   info    → MAX_INFOS     (varsayılan 0)  — zamanla 0'a indirin
#
# Exit: 0 = eşikler içinde, 1 = eşik aşıldı ya da analyzer çalışmadı.
# ─────────────────────────────────────────────────────────────
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

MAX_WARNINGS="${MAX_WARNINGS:-0}"
MAX_INFOS="${MAX_INFOS:-0}"
TARGETS=("${@:-lib}")

echo "🔍 flutter analyze — targets: ${TARGETS[*]}  (warning ≤ ${MAX_WARNINGS}, info ≤ ${MAX_INFOS})"

# --no-fatal-*: süreç kodunu biz sayımla belirleriz.
# Üretilmiş FRB yolları analysis_options.yaml ile hariçtir.
set +e
OUT=$(flutter analyze "${TARGETS[@]}" --no-fatal-infos --no-fatal-warnings 2>&1)
CODE=$?
set -e

echo "$OUT"

ERRORS=$(echo "$OUT" | grep -cE '^\s*error •' || true)
WARNINGS=$(echo "$OUT" | grep -cE '^\s*warning •' || true)
INFOS=$(echo "$OUT" | grep -cE '^\s*info •' || true)

echo "──────────────────────────────────────────────"
echo "Özet: error=${ERRORS}  warning=${WARNINGS}  info=${INFOS}"

# Analyzer hiç çalışmadıysa (çıktıda sorun satırı ve özet yok) sessizce geçme.
if [ "$CODE" -ne 0 ] && [ "$((ERRORS + WARNINGS + INFOS))" -eq 0 ]; then
  echo "❌ Analyzer exited ${CODE} without any issue lines — tool failure."
  exit 1
fi

FAIL=0
if [ "$ERRORS" -gt 0 ]; then
  echo "❌ ${ERRORS} error(s) — error = 0 olmalı."
  FAIL=1
fi
if [ "$WARNINGS" -gt "$MAX_WARNINGS" ]; then
  echo "❌ ${WARNINGS} warning(s) — üst sınır ${MAX_WARNINGS}."
  FAIL=1
fi
if [ "$INFOS" -gt "$MAX_INFOS" ]; then
  echo "❌ ${INFOS} info(s) — üst sınır ${MAX_INFOS}. Düzeltin ya da bilinçli olarak eşiği yükseltin."
  FAIL=1
fi

if [ "$FAIL" -ne 0 ]; then
  echo "Analyzer gate FAILED."
  exit 1
fi
echo "✅ Analyzer gate OK (error=0, warning ≤ ${MAX_WARNINGS}, info ≤ ${MAX_INFOS})"
