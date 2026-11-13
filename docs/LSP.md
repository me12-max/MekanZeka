# Dil sunucuları (Faz 5c)

Yerleşik söz dizimi denetimi (Faz 5a) her platformda sunucusuz çalışır. Daha
derin tanılar için çalışma alanı köküne `.yoza/lsp.json` koyarak bir dil
sunucusu (ör. `rust-analyzer`) bağlayabilirsin.

```json
{
  "servers": [
    { "name": "rust-analyzer", "command": "rust-analyzer", "args": [], "languages": ["rust"] },
    { "name": "pyright", "command": "pyright-langserver", "args": ["--stdio"], "languages": ["python"] }
  ]
}
```

* Tek sunucu için kısa biçim de kabul edilir: `{"server": {"command": "rust-analyzer", "languageId": "rust"}}`.
* `languages`: dosya uzantısından türetilen dil kimlikleri (`rust`, `python`,
  `typescript`, `javascript`, `go`, …; bkz. `workspace_core/src/index.rs`).
* `enabled: false` bir sunucuyu geçici kapatır. En fazla 8 sunucu.

## Güvenlik

`.yoza/lsp.json` bir depodan gelebilir ve komut çalıştırır. Bu yüzden
**hiçbir sunucu otomatik başlamaz**: uygulama açılışta komutları gösteren bir
onay ekranı çıkarır; yalnızca "Başlat"a basılırsa çalıştırılır.

## Platformlar

* Masaüstü / Termux: komut `PATH`'te olmalı.
* Android uygulaması: gömülü sunucu yoktur; komut bulunamazsa "başlatılamadı"
  bildirimi çıkar ve yerleşik denetim çalışmaya devam eder. Uzak sunucu
  stratejisi Faz 6/7 ile kararlaştırılacak.

## Nasıl çalışır

Sunucu bir alt süreçtir (stdio JSON-RPC). Bir okuyucu iş parçacığı yanıtları
ve `publishDiagnostics` bildirimlerini ayıklar; tanılar Workspace'in ortak
önbelleğine yazılır ve Problems'te yerleşik denetimle birleşir. İstekler
zaman aşımıyla sınırlıdır (15 sn; `initialize` 30 sn), takılan bir sunucu
arayüzü kilitlemez. Tanılar asenkron geldiği için uygulama, sunucu etkinken
bir dosyanın sorunlarını 1,2 sn ve 3,5 sn sonra yeniden okur.

## Komutlar (Faz 5d)

Komut paletinde: **Tanıma git** (imlecin altındaki sembolün tanımını açar) ve
**Sembol bilgisini göster** (hover). Her ikisi de kaydedilmemiş metni sunucuya
bildirir. Sunucu yoksa kısa bir bildirim çıkar. Tamamlama listesi köprüde
hazır (`lsp_completion`); editörde açılması sonraki adım.
