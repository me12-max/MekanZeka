#!/usr/bin/env bash
# ============================================================
# freeze_check.sh — Rust tarafı DONDURMA kapısı (bkz. docs/SURUM_DONDURMA.md)
#
# Kullanım (repo kökünden, Termux/Linux):
#   bash scripts/freeze_check.sh            # tüm kapılar (cargo dahil)
#   SKIP_CARGO=1 bash scripts/freeze_check.sh   # yalnız statik denetimler (hızlı)
#
# Çıkış kodu 0 = tüm kapılar geçti. Herhangi biri kalırsa 1.
# Bu betik DEĞİŞTİRMEZ; yalnız denetler.
# ============================================================
set -u
cd "$(dirname "$0")/.."

PASS=0; FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS+1)); }
bad() { echo "  ✗ $1"; FAIL=$((FAIL+1)); }
sec() { echo; echo "── $1"; }

# ── 1. FRB köprü tutarlılığı ─────────────────────────────
sec "FRB köprüsü (Rust ↔ Dart aynı üretimden olmalı)"
RS_HASH=$(grep -oE 'CONTENT_HASH: i32 = -?[0-9]+' src/frb_generated.rs 2>/dev/null | grep -oE -- '-?[0-9]+$' | head -1)
DART_HASH=$(grep -oE 'rustContentHash => -?[0-9]+' flutter_app/lib/src/rust/frb_generated.dart 2>/dev/null | grep -oE -- '-?[0-9]+$' | head -1)
if [ -n "${RS_HASH}" ] && [ "${RS_HASH}" = "${DART_HASH}" ]; then
  ok "içerik özeti eşleşiyor (${RS_HASH})"
else
  bad "içerik özeti uyuşmuyor: rust='${RS_HASH}' dart='${DART_HASH}' (yalnız biri yeniden üretilmiş). Düzeltme: git fetch origin frb-codegen && git checkout origin/frb-codegen -- src/frb_generated.rs  (Dart ile AYNI codegen çalışmasından)"
fi
# bridge/api içindeki her `pub fn/pub async fn` üretilmiş Rust köprüsünde de olmalı.
MISSING=""
for f in $(grep -hoE '^pub (async )?fn [a-z0-9_]+' src/bridge/api/*.rs | awk '{print $NF}' | sort -u); do
  grep -q "$f" src/frb_generated.rs || MISSING="$MISSING $f"
done
if [ -z "$MISSING" ]; then ok "bridge/api uçlarının hepsi frb_generated.rs'te var"
else bad "frb_generated.rs'te olmayan uçlar (codegen yeniden çalıştırılmalı):$MISSING"; fi

# ── 2. Artık dosyalar ────────────────────────────────────
sec "Artık / ölü dosyalar"
STRAY=$(find . \( -path ./target -o -path ./flutter_app/build -o -path ./.git \) -prune -o \
  \( -name '*.orig' -o -name '*.rej' -o -name '*.bak' -o -name '*~' -o -name '*.swp' \) -print)
[ -z "$STRAY" ] && ok "artık dosya yok" || bad "artık dosyalar: $STRAY"
for f in src/security/path.confinement.rs; do
  [ -e "$f" ] && bad "ölü dosya duruyor: $f"
done

# ── 3. Sürüm / araç zinciri tutarlılığı ──────────────────
sec "Sürüm tutarlılığı"
MSRV_TOML=$(grep -E '^rust-version' Cargo.toml | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)
MSRV_CI=$(grep -E "^\s+MSRV:" .github/workflows/ci.yml | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -1)
[ -n "$MSRV_TOML" ] && [ "$MSRV_TOML" = "$MSRV_CI" ] && ok "MSRV Cargo.toml = ci.yml ($MSRV_TOML)" \
  || bad "MSRV uyuşmuyor: Cargo.toml='$MSRV_TOML' ci.yml='$MSRV_CI'"
TERM_V=$(grep -E '^version' mekanzeka-terminal/Cargo.toml | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
head -3 mekanzeka-terminal/CHANGELOG.md | grep -q "$TERM_V" \
  && ok "terminal CHANGELOG üst girdisi = $TERM_V" || bad "terminal CHANGELOG üst girdisi $TERM_V değil"

# ── 4. Belge bağlantıları ────────────────────────────────
sec "Belge bağlantıları (docs/*.md içindeki göreli .md bağlantıları)"
BROKEN=""
for md in docs/*.md; do
  for l in $(grep -oE '\]\(([A-Za-z0-9_./-]+\.md)(#[^)]*)?\)' "$md" | sed -E 's/^\]\(//; s/(#[^)]*)?\)$//'); do
    [ -e "docs/$l" ] || [ -e "$l" ] || BROKEN="$BROKEN $md→$l"
  done
done
[ -z "$BROKEN" ] && ok "kırık bağlantı yok" || bad "kırık bağlantılar:$BROKEN"
# Yer tutucu işaretleri: "(yazılacak)", "**yazılacak**" (düz cümle içindeki kullanım serbest).
PLACEHOLDER='\(yazılacak\)|\*\*yazılacak\*\*'
grep -nE "$PLACEHOLDER" docs/*.md | grep -v "SURUM_DONDURMA" >/dev/null \
  && bad "docs içinde yer tutucu var: $(grep -lE "$PLACEHOLDER" docs/*.md | tr '\n' ' ')" \
  || ok "yer tutucu (yazılacak) kalmadı"

# ── 5. Cargo kapıları ────────────────────────────────────
sec "Cargo kapıları"
if [ "${SKIP_CARGO:-0}" = "1" ]; then
  echo "  (atlandı: SKIP_CARGO=1 — dondurma için ATLANMAMALI)"
else
  # Termux'ta /tmp yazılamaz: TMPDIR'e (yoksa /tmp'ye) güvenli geçici dosya aç.
  GATE_LOG=$(mktemp "${TMPDIR:-/tmp}/freeze_gate.XXXXXX") || { echo "❌ geçici dosya açılamadı"; exit 2; }
  trap 'rm -f "$GATE_LOG"' EXIT
  run() { # run "ad" komut...
    local n="$1"; shift
    if "$@" >"$GATE_LOG" 2>&1; then ok "$n"; else bad "$n  (son satırlar: $(tail -3 "$GATE_LOG" | tr '\n' ' '))"; fi
  }
  run "cargo fmt --check"                         cargo fmt --all -- --check
  run "cargo clippy -D warnings"                  cargo clippy --all-targets -- -D warnings
  run "cargo test (tüm hedefler)"                 cargo test --all-targets
  run "cargo test -p mekanzeka-terminal"           cargo test -p mekanzeka-terminal
  run "cargo test -p mekanzeka-intent"             cargo test -p mekanzeka-intent
  run "cargo test (backend-wasmi)"                cargo test --no-default-features --features backend-wasmi
  command -v cargo-deny >/dev/null && run "cargo deny check" cargo deny check \
    || echo "  (cargo-deny kurulu değil: atlandı — CI 'deny' işi sonucuna bakın)"
fi

echo
echo "══ Özet: $PASS geçti, $FAIL kaldı"
[ "$FAIL" -eq 0 ]
