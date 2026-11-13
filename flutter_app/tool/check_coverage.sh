#!/usr/bin/env bash
# Soft → hard threshold: MIN_COVERAGE_PCT (default 24). Raise over time.
set -euo pipefail
MIN="${MIN_COVERAGE_PCT:-24}"
if [ ! -f coverage/lcov.info ]; then
  echo "coverage/lcov.info missing — run: flutter test --coverage"
  exit 1
fi
# line coverage ≈ hit DA lines / all DA lines
TOTAL=$(grep -c '^DA:' coverage/lcov.info || true)
HIT=$(grep -c '^DA:[0-9]*,[1-9]' coverage/lcov.info || true)
if [ "${TOTAL:-0}" -eq 0 ]; then
  echo "No DA entries in lcov"
  exit 1
fi
PCT=$(( HIT * 100 / TOTAL ))
echo "Line coverage (approx): ${PCT}% (${HIT}/${TOTAL})"
# Bilgilendirme: testlerin hiç yüklemediği dosyalar yüzdeye girmez (asla başarısız olmaz).
python3 tool/coverage_blindspots.py coverage/lcov.info || true
if [ "$PCT" -lt "$MIN" ]; then
  echo "Below MIN_COVERAGE_PCT=${MIN}"
  exit 1
fi
echo "Coverage OK (>= ${MIN}%)"
