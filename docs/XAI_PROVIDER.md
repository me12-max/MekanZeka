# xAI Grok sağlayıcısı

## Mimari

- Transport: OpenAI Chat Completions (`/v1/chat/completions`)
- Catalog: `GET /v1/models`
- `provider_id`: `xai` (first-class; OpenAI ile karışmaz)
- Varsayılan base: `https://api.x.ai/v1`
- Opsiyonel US: `https://us.api.x.ai/v1` (baseUrl alanı)

## Kurulum (dosya kopyası)

```bash
# Rust
cp xai_provider_patch/src/ai/providers/openai_compatible.rs src/ai/providers/
cp xai_provider_patch/src/ai/providers/openai.rs          src/ai/providers/
cp xai_provider_patch/src/ai/providers/mod.rs              src/ai/providers/
cp xai_provider_patch/src/ai/routing/router.rs             src/ai/routing/

# Flutter
cp xai_provider_patch/flutter_app/lib/features/ai_providers/data/ai_provider_service.dart \
   flutter_app/lib/features/ai_providers/data/
cp xai_provider_patch/flutter_app/lib/features/ai_providers/data/ai_model_catalog.dart \
   flutter_app/lib/features/ai_providers/data/
cp xai_provider_patch/flutter_app/test/ai_xai_catalog_test.dart flutter_app/test/
```

## Doğrulama

```bash
cargo test -q
cd flutter_app && flutter test test/ai_xai_catalog_test.dart test/ai_model_catalog_test.dart
```

Cihaz: Ayarlar → xAI Grok → key → modelleri getir → test bağlantı → aktif model.

## Notlar

- Bridge `configure_ai_provider` zaten generic; FRB codegen gerekmez.
- Model adlarını sabitlemeyin; katalog dinamik.
- Reasoning modellerinde net timeout 180s (mevcut client).
