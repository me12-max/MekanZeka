#!/usr/bin/env bash
# =============================================================
# scripts/rename_to_mekanzeka.sh — AetherOS → MekanZeka toplu yeniden adlandırma
#
#   git status                              # temiz olsun (commit/stash)
#   DRY=1 bash scripts/rename_to_mekanzeka.sh   # (isteğe bağlı) sadece say, değiştirme
#   bash scripts/rename_to_mekanzeka.sh
#   git add -A && git commit -m "rename: AetherOS → MekanZeka" && git push
#
# Büyük/küçük harf korunarak çevrilir:
#   AETHEROS/AetherOS/Aetheros/aetheros → MEKANZEKA/MekanZeka/MekanZeka/mekanzeka
#   AETHER/Aether/aether                → MEKAN/Mekan/mekan
# Hem dosya içeriği hem dosya/dizin adları değişir (Kotlin paket dizini,
# sdk/python/aetheros, aether_*.dart dosyaları dahil). *.patch dosyalarına dokunmaz.
#
# Gerekenler: bash, GNU sed, find, git. Varsa cargo: Cargo.lock'u yeniden
# yazar ve `cargo fmt --all` çalıştırır (CI'daki `cargo fmt --check` için şart:
# ad 1 karakter uzadığı için satır sarmaları ve `use` sıralaması değişir).
# İşi bitince bu betiği silebilirsin.
# =============================================================
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

SELF="scripts/rename_to_mekanzeka.sh"
NOTE="docs/RENAME_MEKANZEKA.md"
DRY="${DRY:-0}"
SED_EXPR=(
  -e 's/AETHEROS/MEKANZEKA/g' -e 's/AetherOS/MekanZeka/g'
  -e 's/Aetheros/MekanZeka/g' -e 's/aetheros/mekanzeka/g'
  -e 's/AETHER/MEKAN/g'       -e 's/Aether/Mekan/g'     -e 's/aether/mekan/g'
)
say()  { printf '\033[1;34m[rename]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[rename] UYARI:\033[0m %s\n' "$*"; }

IN_GIT=0
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  IN_GIT=1
  [[ -z "$(git status --porcelain 2>/dev/null)" ]] \
    || warn "çalışma ağacı temiz değil — geri almak kolay olsun diye önce commit/stash önerilir."
  list_files() { git ls-files -z; }
else
  list_files() { find . -type f -not -path './.git/*' -not -path './target/*' \
                   -not -path './stress-reports/*' -print0; }
fi

# ── 1. İçerik ────────────────────────────────────────────────
changed=0
while IFS= read -r -d '' f; do
  [[ "$f" == "$SELF" || "$f" == *.patch || ! -f "$f" ]] && continue
  if grep -Iqi -e aether -- "$f"; then
    (( DRY )) || sed -i "${SED_EXPR[@]}" -- "$f"
    changed=$(( changed + 1 ))
  fi
done < <(list_files)
say "içerik: $changed dosya $( (( DRY )) && echo 'değişecek (DRY)' || echo 'güncellendi')"

# ── 2. Dosya / dizin adları (önce listele, sonra derinden yüzeye taşı) ──
mapfile -d '' paths < <(find . -depth -not -path './.git/*' -not -path './target/*' \
                          -not -path './stress-reports/*' -iname '*aether*' -print0)
renamed=0
for p in "${paths[@]}"; do
  dir="$(dirname "$p")"; base="$(basename "$p")"
  new="$(printf '%s' "$base" | sed "${SED_EXPR[@]}")"
  [[ "$base" == "$new" ]] && continue
  if [[ -e "$dir/$new" ]]; then warn "hedef zaten var, atlandı: $dir/$new"; continue; fi
  if (( ! DRY )); then
    if (( IN_GIT )) && git ls-files --error-unmatch -- "$p" >/dev/null 2>&1; then
      git mv -- "$p" "$dir/$new"
    else
      mv -- "$p" "$dir/$new"
    fi
  fi
  renamed=$(( renamed + 1 ))
done
say "yol adı: $renamed $( (( DRY )) && echo 'değişecek (DRY)' || echo 'yeniden adlandırıldı')"

if (( DRY )); then say "DRY=1 — hiçbir şey değiştirilmedi."; exit 0; fi

# ── 3. Cargo.lock + biçim ────────────────────────────────────
if command -v cargo >/dev/null 2>&1; then
  say "Cargo.lock yeniden yazılıyor (cargo update --workspace --offline)…"
  cargo update --workspace --offline \
    || warn "başarısız — elle çalıştır: cargo update --workspace"
  if cargo fmt --version >/dev/null 2>&1; then
    say "cargo fmt --all…"
    cargo fmt --all || warn "cargo fmt başarısız"
  else
    warn "rustfmt yok — CI'da 'cargo fmt --check' kırılır; rustfmt kurup 'cargo fmt --all' çalıştır."
  fi
else
  warn "cargo yok — çalıştır: cargo update --workspace --offline && cargo fmt --all"
  warn "(yoksa '--locked' derlemeler ve 'cargo fmt --check' kırılır)"
fi

# ── 4. Geçiş notu ────────────────────────────────────────────
mkdir -p docs
cat > "$NOTE" <<'MD'
# AetherOS → MekanZeka: geçiş notları

Ad çakışması nedeniyle proje adı **MekanZeka** oldu. Kırıcı değişiklikler:

| Alan | Eski | Yeni |
|---|---|---|
| Ortam değişkenleri | `AETHEROS_*` | `MEKANZEKA_*` (ör. `AETHEROS_API_KEYS` → `MEKANZEKA_API_KEYS`) |
| Rust crate / ikili | `aetheros`, `aetheros-terminal`, `aetheros-intent`, `aetheros-workspace` | `mekanzeka`, `mekanzeka-terminal`, `mekanzeka-intent`, `mekanzeka-workspace` |
| Android paket kimliği | `com.aetheros.app` | `com.mekanzeka.app` — **yeni uygulama** sayılır, eski kurulum güncellenmez |
| GitHub OAuth callback | `com.aetheros.app://oauth/callback` | `com.mekanzeka.app://oauth/callback` — OAuth App ayarında güncelle |
| Dart paketi | `aetheros_app` | `mekanzeka_app` |
| Yerel kütüphane | `libaetheros.so` | `libmekanzeka.so` |
| WASM host içe aktarımları | `aetheros_log`, `aetheros_now_ms` | `mekanzeka_log`, `mekanzeka_now_ms` (eski WASM modülleri yeniden derlenmeli) |
| Python SDK | `aetheros` / `aetheros-sdk` | `mekanzeka` / `mekanzeka-sdk` |
| Veritabanı dosyası | `aetheros.db` | `mekanzeka.db` (varsayılan yol; `MEKANZEKA_DB_PATH` ile değişir) |
| Yedek | `.aetheros`, `aetheros_backup_version` | `.mekanzeka`, `mekanzeka_backup_version` — eski yedekler içe aktarılamaz |
| Uygulama içi kayıt anahtarı | `aetheros_wasm_modules` | `mekanzeka_wasm_modules` — kayıtlı modüller sıfırlanır |
| Arayüz sınıfları | `Aether*` | `Mekan*` |

Elle yapılacaklar: kendi ortamındaki (Termux profili, `.env`, docker-compose, CI)
`AETHEROS_*` değişkenlerini yeniden adlandır; eski `aetheros.db` verisi gerekiyorsa
dosyayı `mekanzeka.db` olarak taşı. GitHub Actions sır adları (`KEYSTORE_*`, `KEY_*`)
marka içermediği için değişmedi.
MD
say "geçiş notu yazıldı: $NOTE"

# ── 5. Kalıntı denetimi ──────────────────────────────────────
left="$(git grep -Iil aether -- . ":(exclude)$SELF" ":(exclude)$NOTE" ":(exclude)*.patch" 2>/dev/null | wc -l || true)"
say "kalan 'aether' içeren dosya: $left"
say "Köprü dosyaları (frb_generated.*) da yeni adlarla tutarlı güncellendi; 'frb_codegen' iş akışını yeniden çalıştırmak isteğe bağlı."
