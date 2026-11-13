# Performans taban çizgisi (baseline)

**Kaynak:** `benches/runtime_bench.rs` (Criterion 0.7, 30 örnek, 3 sn ölçüm, `--noplot`),
`.github/workflows/bench.yml` iş akışı, GitHub-hosted `ubuntu-latest` runner, Rust 1.99.1, release/bench profili.
**Tarih:** 2026-11-02. **Durum:** ilk ölçüm; önceki çalışma yoktu (`Cache not found for input keys: criterion-…`),
bu yüzden **"change:" karşılaştırması üretilmedi**. Bu çalışma sonraki çalışmaların karşılaştırma tabanıdır.

## 1. Okuma kuralları

- Paylaşımlı runner'da ±5–10 % oynama normaldir; yalnız belirgin ve **tekrarlanan** sapmalar regresyondur.
- Neredeyse tüm ölçümlerde "high severe" aykırı değerler var (paylaşımlı VM gürültüsü). Güven aralıkları çoğunlukla < %3 genişlikte; istisnalar aşağıda belirtilmiştir.
- ≈ 0,6–0,9 ns değerleri (örn. `backpressure/available`, `retry/should_retry_*`, `metrics_process_event_ignored`) ölçüm tabanındadır (döngü + `black_box` ek yükü, ~2 CPU çevrimi). **Bu sayılar "bu işlem 0,6 ns sürer" diye yorumlanmaz**; yalnız "ölçülebilir maliyet yok" anlamına gelir.
- Bu sayılar mutlak kapasite iddiası değildir; aynı donanımda **zaman içindeki değişimi** izlemek içindir.

## 2. Sonuçlar (orta değer; köşeli parantez = %95 güven aralığı)

### Görev kuyruğu (`task_queue`)
| Senaryo | Süre | Verim |
|---|---|---|
| push+pop, 1 görev (aynı öncelik) | 329 ns [326–333] | 3,04 Melem/s |
| push+pop, 1 görev (karışık öncelik) | 379 ns [377–380] | 2,64 Melem/s |
| 100 görev (aynı / karışık) | 29,7 µs / 29,0 µs | 3,37 / 3,45 Melem/s |
| 1000 görev (aynı / karışık) | 284,9 µs / 284,7 µs | 3,51 / 3,51 Melem/s |
| kararlı durum, derinlik 1000 | 270 ns | 3,71 Melem/s |
| `distribution()` (derinlik 1000) | 106 ns | 9,40 Melem/s |

Yorum: maliyet N ile **doğrusal** (100 → 1000 görevde 9,6×), yani işlem başına sabit; derinliğe bağlı bozulma yok. Aynı/karışık öncelik farkı ihmal edilebilir.

### Kuyruk çekişmesi (`task_queue_contention`, üretici sayısı → toplam 250 görev × üretici)
| Üretici | Süre | Verim | Görev başına |
|---|---|---|---|
| 1 | 108,7 µs | 2,30 Melem/s | ≈ 435 ns |
| 2 | 593 µs | 843 Kelem/s | ≈ 1,19 µs |
| 4 | 830 µs [770–914] | 1,20 Melem/s | ≈ 830 ns |

Yorum: tek üreticiden çok üreticiye geçişte görev başına maliyet **~2–2,7×** artıyor (kilit çekişmesi). 4 üreticinin 2'den iyi çıkması ve geniş güven aralığı, runner'ın sınırlı vCPU'su ve zamanlayıcı gürültüsüyle uyumlu; **bu üç noktadan ölçekleme eğrisi çıkarılmamalı.** Çekişme yük altında darboğaz olursa ilk aday: kuyruğu parçalamak (shard) veya kilitsiz yapıya geçmek.

### Zamanlayıcı ve geri basınç
| Senaryo | Süre | Verim |
|---|---|---|
| `scheduler/submit_100` | 12,9 µs (≈ 129 ns/görev) | 7,75 Melem/s |
| `backpressure/acquire_release_uncontended` | 32,1 ns | 31,1 Melem/s |
| `backpressure/available` | 0,62 ns (ölçüm tabanı) | — |
| `backpressure/contended_64_tasks_4_permits` | 57,1 µs (≈ 893 ns/görev) | 1,12 Melem/s |

### Yeniden deneme (`retry`)
`next_delay` jitter'sız 4,06 ns, jitter'lı 7,8 ns (**jitter ≈ +3,8 ns**); deneme sayısından (1…40) **bağımsız**, yani üstel geri çekilme üst sınırı doğru çalışıyor, taşma/pow maliyeti yok. `should_retry_*` ve `classify_wasm_error` ölçüm tabanında (< 1 ns).

### Olay ve metrik (`events_metrics`)
| Senaryo | Süre |
|---|---|
| `bus_publish`, 0 abone | 7,4 ns [6,95–8,17] (en geniş aralık; gürültülü) |
| `bus_publish`, 1 / 4 abone | 19,3 ns / 19,3 ns |
| `metrics_process_event` (sayılan) | 4,98 ns |
| `metrics_snapshot` | 3,12 ns |

Yorum: yayın maliyeti abone sayısına **bağlı değil** (1 ve 4 abone aynı); `tokio::sync::broadcast` ile uyumlu (alıcılar tembel okur). Abone başına maliyet okuma tarafında çıkar ve burada ölçülmüyor.

### Serileştirme (`task_serde`, `TaskDefinition`; etiket sayısı 0 / 8 / 64)
| Etiket | JSON boyut | MsgPack boyut | JSON ser. | MsgPack ser. | JSON deser. | MsgPack deser. |
|---|---|---|---|---|---|---|
| 0 | 525 B | 365 B (−30 %) | 1,23 µs | 0,95 µs | 1,55 µs | 1,27 µs |
| 8 | 756 B | 565 B (−25 %) | 1,38 µs | 1,04 µs | 2,57 µs | 2,06 µs |
| 64 | 2488 B | 2075 B (−17 %) | 2,99 µs | 2,41 µs | 12,7 µs | 10,4 µs |

Yorum: MessagePack **her boyutta** ~%17–30 daha küçük, serileştirmede ~%20–25, çözmede ~%18–20 daha hızlı. Çözme maliyeti etiket başına ≈ 130–180 ns (HashMap yerleştirme + ayırma) ile doğrusal. **Karar girdisi:** kalıcı depolama/ağ için MessagePack tercih edilebilir; JSON insan okunabilirliği ve API uyumu için kalır.

### Güvenlik denetimleri (`security`)
| Senaryo | Süre | Verim |
|---|---|---|
| `command_policy` deny / ask / allow-adayı | 194 / 318 / 231 ns | 5,1 / 3,1 / 4,3 Melem/s |
| `path_confinement` içeride | 6,52 µs | 153 Kelem/s |
| `path_confinement` çok argüman | 10,9 µs | 91,6 Kelem/s |
| `path_confinement` kaçış reddi | 3,77 µs | 265 Kelem/s |

Yorum: güvenlik denetimleri hat üzerinde **en pahalı kalem** (yol denetimi µs mertebesi, büyük olasılıkla dosya sistemi çağrıları) ama bir süreç başlatmanın veya ağ çağrısının yanında ihmal edilebilir. Reddedilen yol, kabul edilenden hızlı (erken çıkış) — kötü niyetli girdi ek maliyet yaratmıyor.

## 3. Sonuç ve eylemler

1. **Darboğaz yok:** tüm sıcak yollar mikro-saniye altı veya mikro-saniye mertebesinde; sistem ihtiyacı I/O ve WASM yürütmesi belirler, bu çekirdek yapılar değil.
2. **Tek dikkat noktası:** çok üreticili kuyruk çekişmesi (görev başına ~2–2,7× artış). Gerçek yükte ölçülene kadar optimizasyon yapılmaz.
3. **Öneri (karar bekliyor):** kalıcı depolama biçimi için MessagePack değerlendirilsin (boyut ve hız kazancı tutarlı).
4. **İzleme:** `bench.yml` haftalık çalışır (pazartesi 03:00 UTC). İkinci çalışmadan itibaren Criterion `change:` satırları üretir; **%10'u aşan ve iki ardışık çalışmada tekrarlanan** sapma inceleme konusudur.
5. **Ölçüm kapsamı dışı:** WASM yürütme süresi, persistans (sled) G/Ç, ağ/REST gecikmesi, bellek kullanımı, mobil cihaz (ARM) performansı. Release öncesi hedef donanımda ayrıca ölçülmelidir.
