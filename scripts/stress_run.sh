#!/usr/bin/env bash
# =============================================================
# scripts/stress_run.sh — tek komutla stres testi + README verisi
#
#   bash scripts/stress_run.sh
#
# Şifre / API anahtarı SORMAZ: her çalıştırmada rastgele API anahtarı,
# admin anahtarı ve JWT secret üretir, sunucuyu 127.0.0.1'de boş bir
# portta, geçici bir veritabanıyla açar, stress_test_final.sh'i koşar,
# sunucuyu kapatır ve özeti docs/STRESS_RESULTS.md'ye yazar.
# sudo gerektirmez; hiçbir şey kurmaz.
#
# Çıktılar:
#   docs/STRESS_RESULTS.md                  → README'ye eklenecek özet (commit'lenir)
#   stress-reports/<tarih>/output.txt       → ham çıktı (git'e girmez)
#   stress-reports/<tarih>/server.log       → sunucu günlüğü (git'e girmez)
#
# Ortam değişkenleri (hepsi isteğe bağlı):
#   AETHEROS_BIN      hazır ikili (varsayılan: target/release/aetheros)
#   AETHEROS_BACKEND  derleme arka ucu (varsayılan: backend-wasmi — Android'e giden)
#   REBUILD=1         ikili güncel olsa da yeniden derle
#   PORT              başlangıç portu (varsayılan: 18080)
#   VERBOSE=1         stress_test_final.sh ayrıntılı çıktı
# Gereken araçlar: curl jq awk bc (Termux: pkg install curl jq bc)
# =============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BACKEND="${AETHEROS_BACKEND:-backend-wasmi}"
BIN="${AETHEROS_BIN:-$ROOT/target/release/aetheros}"
STAMP="$(date +%Y%m%d-%H%M%S)"
REPORT_DIR="$ROOT/stress-reports/$STAMP"
RESULT_MD="$ROOT/docs/STRESS_RESULTS.md"

say() { printf '\033[1;34m[stress]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[stress] HATA:\033[0m %s\n' "$*" >&2; exit 1; }

for dep in curl jq awk bc; do
  command -v "$dep" >/dev/null 2>&1 \
    || die "'$dep' yok. Termux: pkg install curl jq bc   |   Debian/Ubuntu: apt install $dep"
done

rand_hex() { head -c "$1" /dev/urandom | od -An -vtx1 | tr -d ' \n'; }
port_busy() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

# ── 1. İkili: yoksa ya da kaynak daha yeniyse derle ──────────
need_build=0
if [[ ! -x "$BIN" || -n "${REBUILD:-}" ]]; then
  need_build=1
elif [[ -n "$(find src aetheros-terminal/src aetheros-intent/src Cargo.toml \
          -newer "$BIN" \( -name '*.rs' -o -name Cargo.toml \) 2>/dev/null | head -1)" ]]; then
  need_build=1
fi
if (( need_build )) && [[ -z "${AETHEROS_BIN:-}" ]]; then
  say "release ikilisi derleniyor ($BACKEND) — ilk seferde uzun sürebilir…"
  cargo build --release --locked --no-default-features --features "$BACKEND" --bin aetheros
fi
[[ -x "$BIN" ]] || die "ikili bulunamadı: $BIN"

# ── 2. Boş port + geçici ortam ───────────────────────────────
PORT="${PORT:-18080}"
while port_busy "$PORT"; do PORT=$(( PORT + 1 )); (( PORT < 18200 )) || die "boş port yok"; done

WORK="$(mktemp -d)"
mkdir -p "$REPORT_DIR"
SERVER_PID=""
cleanup() {
  if [[ -n "$SERVER_PID" ]] && kill -0 "$SERVER_PID" 2>/dev/null; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
  [[ -f "$WORK/server.log" ]] && cp "$WORK/server.log" "$REPORT_DIR/server.log" || true
  rm -rf "$WORK"
}
trap cleanup EXIT INT TERM

API_KEY="stress-$(rand_hex 12)"
ADMIN_KEY="admin-$(rand_hex 16)"
JWT_SECRET="$(rand_hex 32)"

# ── 3. Sunucuyu başlat ───────────────────────────────────────
say "sunucu 127.0.0.1:$PORT üzerinde başlatılıyor (geçici veritabanı)"
AETHEROS_ADDR="127.0.0.1:$PORT" \
AETHEROS_DB_PATH="$WORK/aetheros.db" \
AETHEROS_API_KEYS="$API_KEY" \
AETHEROS_API_KEY_ROLE="operator" \
AETHEROS_ADMIN_KEY="$ADMIN_KEY" \
AETHEROS_JWT_SECRET="$JWT_SECRET" \
  "$BIN" >"$WORK/server.log" 2>&1 &
SERVER_PID=$!

# ── 4. Stres testi ───────────────────────────────────────────
VERSION="$(sed -n 's/^version *= *"\(.*\)"/\1/p' Cargo.toml | head -1)"
RAW="$REPORT_DIR/output.txt"
set +e
AETHEROS_URL="http://127.0.0.1:$PORT" \
AETHEROS_API_KEY="$API_KEY" \
AETHEROS_ADMIN_KEY="$ADMIN_KEY" \
AETHEROS_PID="$SERVER_PID" \
EXPECT_VERSION="$VERSION" \
  bash "$ROOT/scripts/stress_test_final.sh" 2>&1 | tee "$RAW"
RC=${PIPESTATUS[0]}
set -e

# ── 5. README özeti ──────────────────────────────────────────
ESC="$(printf '\033')"
CLEAN="$REPORT_DIR/output.clean.txt"
sed "s/${ESC}\[[0-9;]*[A-Za-z]//g" "$RAW" > "$CLEAN"

pick()  { grep -m1 -E "$1" "$CLEAN" 2>/dev/null || true; }
trim()  { sed -E 's/^[[:space:]→✓✗⚠]+//; s/[[:space:]]+$//'; }

PASSED="$(pick 'PASSED :' | awk '{print $NF}')"
FAILED="$(pick 'FAILED :' | awk '{print $NF}')"
WARNED="$(pick 'WARNED :' | awk '{print $NF}')"
ELAPSED="$(pick 'Toplam süre' | sed -E 's/.*: *//')"
LAT="$(grep -E 'p50=' "$CLEAN" | head -1 | trim)"
TPS="$(pick 'Gönderim throughput' | trim | sed -E 's/^Gönderim throughput: *//')"
RAM_ROUNDS="$(grep -E '^[[:space:]]*→?[[:space:]]*Tur [0-9]+:' "$CLEAN" | trim || true)"
RAM_VERDICT="$(grep -E 'RAM stabil|RAM büyümesi|Bellek sızıntısı' "$CLEAN" | head -1 | trim)"
DELTAS="$(grep -E '^[[:space:]]+(completed|failed|retried)[[:space:]]*:' "$CLEAN" | trim || true)"
FAIL_LINES="$(grep -E '^[[:space:]]*✗' "$CLEAN" | trim || true)"

DEVICE="$(uname -m)"
if command -v getprop >/dev/null 2>&1; then
  DEVICE="$(getprop ro.product.model 2>/dev/null || true) ($DEVICE, Termux)"
fi
CORES="$(nproc 2>/dev/null || echo '?')"
MEM_MB="$(awk '/MemTotal/{printf "%.0f", $2/1024}' /proc/meminfo 2>/dev/null || echo '?')"
RUSTV="$(rustc --version 2>/dev/null | awk '{print $2}' || echo '?')"
SHA="$(git rev-parse --short HEAD 2>/dev/null || echo '?')"

mkdir -p "$(dirname "$RESULT_MD")"
{
  echo "# Stres testi sonuçları"
  echo
  echo "_Otomatik üretildi: \`bash scripts/stress_run.sh\` — $(date '+%Y-%m-%d %H:%M')_"
  echo
  echo "| | |"
  echo "|---|---|"
  echo "| Sürüm | v${VERSION} (\`${SHA}\`) |"
  echo "| Cihaz | ${DEVICE} · ${CORES} çekirdek · ${MEM_MB} MB RAM |"
  echo "| Derleme | release · \`${AETHEROS_BACKEND:-$BACKEND}\` · rustc ${RUSTV} |"
  echo "| Toplam süre | ${ELAPSED:-?} |"
  echo "| Kontroller | ✅ ${PASSED:-?} geçti · ❌ ${FAILED:-?} kaldı · ⚠️ ${WARNED:-?} uyarı |"
  echo
  echo "## Öne çıkanlar"
  echo
  echo "- **Görev gönderim gecikmesi** (\`POST /tasks\`, HTTP 202'ye kadar): \`${LAT:-veri yok}\`"
  echo "- **Gönderim throughput'u** (1000 görev, 100'erli paralel gruplar): \`${TPS:-veri yok}\`"
  echo "- **Bellek**: ${RAM_VERDICT:-veri yok}"
  echo
  echo "> Not: throughput ve gecikme, HTTP üzerinden görevin **kabul edilme** hızını ölçer"
  echo "> (istemci tarafı \`curl\` süreci başlatma maliyeti dahil); WASM yürütme süresi değildir."
  echo "> Mikro-ölçümler için \`cargo bench --bench runtime_bench\` (\`bench.yml\`)."
  if [[ -n "$RAM_ROUNDS" ]]; then
    echo
    echo "### Dayanıklılık turları"
    echo
    echo '```'
    echo "$RAM_ROUNDS"
    echo '```'
  fi
  if [[ -n "$DELTAS" ]]; then
    echo
    echo "### Metrik tutarlılığı (başlangıç → bitiş)"
    echo
    echo '```'
    echo "$DELTAS"
    echo '```'
  fi
  if [[ -n "$FAIL_LINES" ]]; then
    echo
    echo "### Başarısız kontroller"
    echo
    echo '```'
    echo "$FAIL_LINES"
    echo '```'
  fi
} > "$RESULT_MD"

say "özet yazıldı : docs/STRESS_RESULTS.md"
say "ham çıktı    : stress-reports/$STAMP/output.txt"
exit "$RC"
