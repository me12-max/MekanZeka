// ============================================================
// src/ai/providers/net.rs
//
// Bulut provider'ları (Anthropic/OpenAI/Gemini) için ortak HTTP katmanı.
//
// Neden: `reqwest::Client::new()` zaman aşımsızdı ve havuzdaki boşta
// bağlantıları yeniden kullanıyordu. Mobil ağda NAT/operatör boşta
// bağlantıyı sessizce kapatır; sonraki istek "Bağlantı kurulamadı"
// diye düşüyordu (internet iyi olsa bile, özellikle birkaç adımlık
// agent çalıştırmalarında). Burada:
//   • bağlantı/toplam zaman aşımı, kısa boşta-bağlantı ömrü, TCP keepalive
//   • geçici hatalarda (bağlantı/zaman aşımı, 502/503/504/529) en çok 3
//     deneme (1 sn, 3 sn bekleyerek)
//   • hata mesajına GERÇEK neden zinciri eklenir (URL'siz — Gemini'de
//     anahtar URL'dedir) → sorun artık teşhis edilebilir.
// ============================================================

use std::time::Duration;

use tracing::warn;

use crate::ai::errors::AiError;

const MAX_ATTEMPTS: usize = 3;
/// 429 (istek sınırı) için daha sabırlı: sunucunun söylediği süre kadar bekler.
const MAX_RATE_ATTEMPTS: usize = 4;
const MAX_RATE_WAIT_SECS: u64 = 45;

pub fn build_client() -> reqwest::Client {
    reqwest::Client::builder()
        .connect_timeout(Duration::from_secs(15))
        .timeout(Duration::from_secs(180))
        .pool_idle_timeout(Duration::from_secs(10))
        .pool_max_idle_per_host(0)
        .tcp_keepalive(Duration::from_secs(30))
        .user_agent("mekanzeka-agent")
        .build()
        .unwrap_or_else(|_| reqwest::Client::new())
}

/// 502/503/504/529 (aşırı yük) geçicidir; 429 ve 4xx değildir.
pub fn is_retryable_status(code: u16) -> bool {
    matches!(code, 502 | 503 | 504 | 529)
}

fn backoff(attempt: usize) -> Duration {
    Duration::from_secs(match attempt {
        1 => 1,
        _ => 3,
    })
}

/// `Retry-After` başlığı (saniye).
pub fn retry_after_header(headers: &reqwest::header::HeaderMap) -> Option<u64> {
    headers
        .get(reqwest::header::RETRY_AFTER)?
        .to_str()
        .ok()?
        .trim()
        .parse::<u64>()
        .ok()
}

fn leading_number(s: &str) -> Option<f64> {
    let t = s.trim_start();
    let end = t
        .find(|c: char| !(c.is_ascii_digit() || c == '.'))
        .unwrap_or(t.len());
    t[..end].parse::<f64>().ok()
}

/// Gövdeden bekleme süresi: Gemini `"retryDelay": "23s"`, OpenAI
/// "Please try again in 6.2s" / "...in 350ms". Saniyeye yukarı yuvarlanır.
pub fn retry_delay_from_body(body: &str) -> Option<u64> {
    if let Some(i) = body.find("retryDelay") {
        let rest = &body[i + "retryDelay".len()..];
        let q = rest.find(|c: char| c.is_ascii_digit())?;
        let n = leading_number(&rest[q..])?;
        return Some(n.ceil() as u64);
    }
    if let Some(i) = body.find("try again in ") {
        let rest = &body[i + "try again in ".len()..];
        let n = leading_number(rest)?;
        let unit_ms = rest
            .trim_start()
            .trim_start_matches(|c: char| c.is_ascii_digit() || c == '.')
            .starts_with("ms");
        let secs = if unit_ms { n / 1000.0 } else { n };
        return Some(secs.ceil() as u64);
    }
    None
}

/// 429 sonrası bekleme: sunucu süreyi söylüyorsa o (+1 sn pay), yoksa 5/15/30 sn.
pub fn rate_wait(header: Option<u64>, body: Option<u64>, attempt: usize) -> Duration {
    let secs = match header.or(body) {
        Some(n) => n.saturating_add(1),
        None => match attempt {
            1 => 5,
            2 => 15,
            _ => 30,
        },
    };
    Duration::from_secs(secs.clamp(1, MAX_RATE_WAIT_SECS))
}

/// "üst neden: alt neden: …" (yinelenen parçalar atlanır).
pub fn error_chain(e: &dyn std::error::Error) -> String {
    let mut parts: Vec<String> = vec![e.to_string()];
    let mut cur = e.source();
    while let Some(s) = cur {
        let t = s.to_string();
        if parts.last() != Some(&t) {
            parts.push(t);
        }
        cur = s.source();
    }
    parts.join(": ")
}

fn describe(e: reqwest::Error, attempts: usize) -> AiError {
    let transient = e.is_connect() || e.is_timeout();
    let kind = if e.is_timeout() {
        "zaman aşımı"
    } else if e.is_connect() {
        "bağlantı kurulamadı"
    } else {
        "istek başarısız"
    };
    let cause = error_chain(&e.without_url());
    let message = if transient {
        format!(
            "Bağlantı kurulamadı — internet bağlantını kontrol et ve tekrar dene. ({kind}, {attempts} deneme: {cause})"
        )
    } else {
        format!("{kind} ({attempts} deneme): {cause}")
    };
    AiError::ProviderFailure { message }
}

/// İsteği gönderir; geçici hatalarda yeniden dener.
pub async fn send_with_retry(
    request: reqwest::RequestBuilder,
    provider: &str,
) -> Result<reqwest::Response, AiError> {
    let mut attempt = 1usize;
    loop {
        let Some(this) = request.try_clone() else {
            // Klonlanamayan (akış gövdeli) istek: tek deneme.
            return request.send().await.map_err(|e| describe(e, 1));
        };
        let mut wait = backoff(attempt);
        match this.send().await {
            Ok(resp) => {
                let code = resp.status().as_u16();
                if code == 429 && attempt < MAX_RATE_ATTEMPTS {
                    // Gövdeyi okumak yanıtı tüketir; yalnızca yeniden DENEYECEKSEK okuruz.
                    let hdr = retry_after_header(resp.headers());
                    let body = resp.text().await.unwrap_or_default();
                    wait = rate_wait(hdr, retry_delay_from_body(&body), attempt);
                    warn!(
                        provider,
                        attempt,
                        wait_secs = wait.as_secs(),
                        "istek sınırı (429), bekleniyor"
                    );
                } else if is_retryable_status(code) && attempt < MAX_ATTEMPTS {
                    warn!(
                        provider,
                        status = code,
                        attempt,
                        "geçici sunucu hatası, yeniden deneniyor"
                    );
                } else {
                    return Ok(resp);
                }
            }
            Err(e) => {
                let retry = (e.is_connect() || e.is_timeout() || e.is_request())
                    && !e.is_builder()
                    && attempt < MAX_ATTEMPTS;
                if !retry {
                    return Err(describe(e, attempt));
                }
                warn!(provider, attempt, error = %error_chain(&e.without_url()), "ağ hatası, yeniden deneniyor");
            }
        }
        tokio::time::sleep(wait).await;
        attempt += 1;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fmt;

    #[derive(Debug)]
    struct E(&'static str, Option<Box<E>>);
    impl fmt::Display for E {
        fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
            write!(f, "{}", self.0)
        }
    }
    impl std::error::Error for E {
        fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
            self.1
                .as_deref()
                .map(|e| e as &(dyn std::error::Error + 'static))
        }
    }

    #[test]
    fn chain_joins_causes_and_dedupes() {
        let e = E(
            "send",
            Some(Box::new(E("connect", Some(Box::new(E("connect", None)))))),
        );
        assert_eq!(error_chain(&e), "send: connect");
    }

    #[test]
    fn retryable_statuses() {
        for c in [502, 503, 504, 529] {
            assert!(is_retryable_status(c));
        }
        for c in [200, 400, 401, 429, 500] {
            assert!(!is_retryable_status(c));
        }
    }

    #[test]
    fn parses_server_suggested_delays() {
        assert_eq!(
            retry_delay_from_body(r#"{"error":{"details":[{"retryDelay": "23s"}]}}"#),
            Some(23)
        );
        assert_eq!(retry_delay_from_body(r#""retryDelay":"6.2s""#), Some(7));
        assert_eq!(
            retry_delay_from_body("Please try again in 6.2s. Visit"),
            Some(7)
        );
        assert_eq!(retry_delay_from_body("Please try again in 350ms."), Some(1));
        assert_eq!(retry_delay_from_body("alakasız"), None);
        let mut h = reqwest::header::HeaderMap::new();
        h.insert(reqwest::header::RETRY_AFTER, "12".parse().unwrap());
        assert_eq!(retry_after_header(&h), Some(12));
        assert_eq!(retry_after_header(&reqwest::header::HeaderMap::new()), None);
    }

    #[test]
    fn rate_wait_is_bounded() {
        assert_eq!(rate_wait(Some(10), None, 1), Duration::from_secs(11));
        assert_eq!(rate_wait(None, Some(20), 1), Duration::from_secs(21));
        assert_eq!(
            rate_wait(Some(3600), None, 1),
            Duration::from_secs(MAX_RATE_WAIT_SECS)
        );
        assert_eq!(rate_wait(None, None, 1), Duration::from_secs(5));
        assert_eq!(rate_wait(None, None, 3), Duration::from_secs(30));
    }

    #[test]
    fn backoff_grows() {
        assert!(backoff(2) > backoff(1));
    }

    #[test]
    fn client_builds() {
        let _ = build_client();
    }
}
