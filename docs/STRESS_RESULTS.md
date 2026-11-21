# Stres testi sonuçları

_Otomatik üretildi: `bash scripts/stress_run.sh` — 2026-11-21 08:21_

| | |
|---|---|
| Sürüm | v0.1.0 (`7954a88`) |
| Cihaz | 2404ARN45A (aarch64, Termux) · 8 çekirdek · 7650 MB RAM |
| Derleme | release · `backend-wasmi` · rustc 1.100.0 |
| Toplam süre | 95s |
| Kontroller | ✅ 77 geçti · ❌ 0 kaldı · ⚠️ 3 uyarı |

## Öne çıkanlar

- **Görev gönderim gecikmesi** (`POST /tasks`, HTTP 202'ye kadar): `ort=85ms  p50=85ms  p95=94ms  p99=98ms  max=98ms  n=200`
- **Gönderim throughput'u** (1000 görev, 100'erli paralel gruplar): `51.3 task/sn`
- **Bellek**: RAM stabil: +.4MB (12.8→13.2 MB)

> Not: throughput ve gecikme, HTTP üzerinden görevin **kabul edilme** hızını ölçer
> (istemci tarafı `curl` süreci başlatma maliyeti dahil); WASM yürütme süresi değildir.
> Mikro-ölçümler için `cargo bench --bench runtime_bench` (`bench.yml`).

### Dayanıklılık turları

```
Tur 1: 1980ms | RAM: 12.8 MB
Tur 2: 2047ms | RAM: 12.6 MB
Tur 3: 1901ms | RAM: 12.7 MB
Tur 4: 1917ms | RAM: 12.8 MB
Tur 5: 1857ms | RAM: 13.2 MB
```

### Metrik tutarlılığı (başlangıç → bitiş)

```
completed : 0 → 2019  (Δ=2019)
failed    : 0    → 102     (Δ=102)
retried   : 0   → 0    (Δ=0)
```
