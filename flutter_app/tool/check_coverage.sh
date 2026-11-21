#!/usr/bin/env bash
# Soft → hard threshold: MIN_COVERAGE_PCT (default 24). Raise over time.
#
# COVERAGE_BASIS (varsayılan: total)
#   total        eşik, lcov'daki TÜM satırlara uygulanır (eski davranış)
#   handwritten  eşik, üretilmiş kod HARİÇ yüzdeye uygulanır
# Üretilmiş kod: lib/src/rust/** (FRB), *.g.dart, *.freezed.dart, app_localizations*.dart
# Her iki yüzde de her zaman yazdırılır; yalnızca eşiğin hangisine uygulanacağı değişir.
set -euo pipefail
MIN="${MIN_COVERAGE_PCT:-24}"
BASIS="${COVERAGE_BASIS:-total}"
LCOV=coverage/lcov.info
if [ ! -f "$LCOV" ]; then
  echo "coverage/lcov.info missing — run: flutter test --coverage"
  exit 1
fi

# Tek geçiş: S = özet (elle T/H, üretilmiş T/H), F = elle yazılmış dosya başına
# (kapsanmayan, vurulan, toplam, yol). DA:satır,vuruş[,sağlama] biçimi.
STATS=$(awk -v OFS='\t' '
  function is_gen(p) {
    return (p ~ /(^|\/)lib\/src\/rust\// || p ~ /\.g\.dart$/ ||
            p ~ /\.freezed\.dart$/ || p ~ /(^|\/)app_localizations[^\/]*\.dart$/)
  }
  /^SF:/ { sf = substr($0, 4); gen = is_gen(sf); th = 0; hh = 0; next }
  /^DA:/ { split(substr($0, 4), a, ","); th++; if (a[2] + 0 > 0) hh++; next }
  /^end_of_record/ {
    if (sf != "") {
      if (gen) { GT += th; GH += hh }
      else     { HT += th; HH += hh; print "F", th - hh, hh, th, sf }
    }
    sf = ""; next
  }
  END { print "S", HT + 0, HH + 0, GT + 0, GH + 0 }
' "$LCOV")

read -r _ HT HH GT GH < <(printf '%s\n' "$STATS" | awk '$1 == "S"')
TOTAL=$(( HT + GT ))
HIT=$(( HH + GH ))
if [ "$TOTAL" -eq 0 ]; then
  echo "No DA entries in lcov"
  exit 1
fi
PCT=$(( HIT * 100 / TOTAL ))
echo "Line coverage (approx): ${PCT}% (${HIT}/${TOTAL})"

HPCT=""
if [ "$HT" -gt 0 ]; then
  HPCT=$(( HH * 100 / HT ))
  echo "  elle yazılmış kod : ${HPCT}% (${HH}/${HT})"
fi
if [ "$GT" -gt 0 ]; then
  echo "  üretilmiş kod     : $(( GH * 100 / GT ))% (${GH}/${GT}) — FRB, freezed, *.g.dart, l10n"
fi

# En çok kapsanmamış satırı olan elle yazılmış dosyalar (≥20 satır): en etkili hedefler.
TOP=$(printf '%s\n' "$STATS" | awk -F'\t' '$1 == "F" && $4 >= 20 {
        printf "%5d  %3d%%  (%d/%d)  %s\n", $2, int($3 * 100 / $4), $3, $4, $5
      }' | sort -rn | head -15 || true)
if [ -n "$TOP" ]; then
  echo "Kapsanmayan satırı en çok olan 15 elle yazılmış dosya (kapsanmayan  oran  vurulan/toplam):"
  printf '%s\n' "$TOP" | sed 's/^/  /'
fi

# Bilgilendirme: testlerin hiç yüklemediği dosyalar yüzdeye girmez (asla başarısız olmaz).
python3 tool/coverage_blindspots.py coverage/lcov.info || true

# GitHub iş özeti (telefonda Actions sayfasında görünür).
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Flutter kapsamı"
    echo
    echo "| | Kapsam | Satır |"
    echo "|---|---|---|"
    echo "| Toplam | ${PCT}% | ${HIT}/${TOTAL} |"
    [ -n "$HPCT" ] && echo "| Elle yazılmış | ${HPCT}% | ${HH}/${HT} |"
    [ "$GT" -gt 0 ] && echo "| Üretilmiş | $(( GH * 100 / GT ))% | ${GH}/${GT} |"
    echo
    echo "Eşik: ${MIN}% (${BASIS})"
  } >> "$GITHUB_STEP_SUMMARY"
fi

case "$BASIS" in
  total)       GATE=$PCT ;;
  handwritten)
    if [ -z "$HPCT" ]; then echo "Elle yazılmış kod satırı yok"; exit 1; fi
    GATE=$HPCT ;;
  *) echo "COVERAGE_BASIS geçersiz: '${BASIS}' (total | handwritten)"; exit 1 ;;
esac
if [ "$GATE" -lt "$MIN" ]; then
  echo "Below MIN_COVERAGE_PCT=${MIN} (${BASIS}: ${GATE}%)"
  exit 1
fi
echo "Coverage OK (>= ${MIN}%, ${BASIS}: ${GATE}%)"
