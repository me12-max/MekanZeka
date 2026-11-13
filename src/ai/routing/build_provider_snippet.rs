// ── REPLACE build_provider() match arms in src/ai/routing/router.rs ──
// (import ekle: use crate::ai::providers::openai_compatible::OpenAiCompatibleProvider;)
//
// "openai" arm'ı OpenAiProvider::from_key ile kalabilir (type alias).
// Yeni arm:

        "xai" => {
            let key = api_key.ok_or(AiError::ProviderUnavailable)?;
            let mut provider = OpenAiCompatibleProvider::xai_from_key(key);
            if let Some(url) = base_url {
                if !url.trim().is_empty() {
                    provider = provider.with_base_url(url);
                }
            }
            if let Some(m) = model {
                if !m.trim().is_empty() {
                    provider = provider.with_model(m);
                }
            }
            Ok(Arc::new(provider))
        }

// openai arm'ına da isteğe bağlı custom base_url (Azure vb.):
        "openai" => {
            let key = api_key.ok_or(AiError::ProviderUnavailable)?;
            let mut provider = OpenAiProvider::from_key(key);
            if let Some(url) = base_url {
                if !url.trim().is_empty() {
                    provider = provider.with_base_url(url);
                }
            }
            if let Some(m) = model {
                if !m.trim().is_empty() {
                    provider = provider.with_model(m);
                }
            }
            Ok(Arc::new(provider))
        }
