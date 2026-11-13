#!/usr/bin/env bash
# God-file guard: tüm lib/ taranır (üretilmiş kod hariç).
#   - features/, ui/views/ → MAX_DART_LINES (varsayılan 450)
#   - ui/shell/            → MAX_SHELL_LINES (varsayılan 550)
#   - diğer lib/ dizinleri → MAX_OTHER_LINES (varsayılan 450)
# Mevcut büyük dosyalar BASELINE'da: üst sınırları bugünkü boyut + küçük pay.
# Bu dosyalar BÜYÜYEMEZ; böldükçe satırı baseline'dan silin / sınırı düşürün.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAX="${MAX_DART_LINES:-450}"
SHELL_MAX="${MAX_SHELL_LINES:-550}"
OTHER_MAX="${MAX_OTHER_LINES:-450}"
FAIL=0

baseline_for() {
  case "$1" in
    lib/ui/widgets/aether_code_editor.dart) echo 820 ;;
    lib/application/services/frb_agent_service.dart) echo 760 ;;
    lib/application/application.dart) echo 630 ;;
    lib/ui/design/aether_theme.dart) echo 510 ;;
    *) echo "" ;;
  esac
}

while IFS= read -r f; do
  rel="${f#$ROOT/}"
  n=$(wc -l < "$f")
  limit=$OTHER_MAX
  case "$rel" in
    lib/features/*|lib/ui/views/*) limit=$MAX ;;
    lib/ui/shell/*) limit=$SHELL_MAX ;;
  esac
  base="$(baseline_for "$rel")"
  [ -n "$base" ] && limit=$base
  if [ "$n" -gt "$limit" ]; then
    echo "OVERSIZE ($n > $limit): $rel"
    FAIL=1
  fi
done < <(find "$ROOT/lib" -name '*.dart' \
  ! -path '*/lib/src/rust/*' ! -path '*/lib/l10n/*' \
  ! -name '*.g.dart' ! -name '*.freezed.dart' | sort)

if [ "$FAIL" -ne 0 ]; then
  echo "File size check failed."
  exit 1
fi
echo "File size check OK (features/views ${MAX}, shell ${SHELL_MAX}, other ${OTHER_MAX}; 4 baseline istisna)."
