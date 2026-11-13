//! `.yoza/lsp.json` — çalışma alanına özel dil sunucusu tanımları.
//!
//! (Tek sunucu için `{ "server": { "command": …, "languageId": "rust" } }` da kabul edilir.)
//!
//! ```json
//! { "servers": [
//!   { "name": "rust-analyzer", "command": "rust-analyzer",
//!     "args": [], "languages": ["rust"] }
//! ] }
//! ```
//!
//! GÜVENLİK: dosya depodan gelebilir; bu yüzden sunucular **asla otomatik**
//! başlatılmaz. Başlatma kullanıcının açık eylemiyle (onay ekranı) yapılır.

use serde_json::Value;

/// Çalışma alanı köküne göre yapılandırma dosyası yolu.
pub const CONFIG_PATH: &str = ".yoza/lsp.json";
const MAX_SERVERS: usize = 8;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LspServerConfig {
    pub name: String,
    pub command: String,
    pub args: Vec<String>,
    pub languages: Vec<String>,
}

fn str_list(v: Option<&Value>, what: &str) -> Result<Vec<String>, String> {
    match v {
        None | Some(Value::Null) => Ok(Vec::new()),
        Some(Value::Array(a)) => a
            .iter()
            .map(|x| {
                x.as_str()
                    .map(str::to_owned)
                    .ok_or_else(|| format!("`{what}` yalnızca metin içermeli"))
            })
            .collect(),
        Some(_) => Err(format!("`{what}` bir dizi olmalı")),
    }
}

/// Yapılandırma metnini ayrıştırır. `enabled: false` olan sunucular atlanır.
/// Hata iletileri kullanıcıya gösterilir (Türkçe).
pub fn parse_config(text: &str) -> Result<Vec<LspServerConfig>, String> {
    let root: Value = serde_json::from_str(text).map_err(|e| format!("lsp.json okunamadı: {e}"))?;
    // Biçimler: `{"servers":[{…}]}` (önerilen) veya tek sunucu için `{"server":{…}}`.
    let single;
    let servers: &[Value] = if let Some(a) = root.get("servers").and_then(Value::as_array) {
        a
    } else if let Some(o) = root.get("server").filter(|v| v.is_object()) {
        single = [o.clone()];
        &single
    } else {
        return Err("lsp.json içinde `servers` dizisi (veya `server` nesnesi) yok".to_string());
    };
    if servers.len() > MAX_SERVERS {
        return Err(format!("en fazla {MAX_SERVERS} sunucu tanımlanabilir"));
    }
    let mut out = Vec::new();
    for (i, s) in servers.iter().enumerate() {
        let n = i + 1;
        if s.get("enabled").and_then(Value::as_bool) == Some(false) {
            continue;
        }
        let command = s
            .get("command")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|c| !c.is_empty())
            .ok_or_else(|| format!("{n}. sunucuda `command` eksik"))?
            .to_string();
        // `languages` dizisi ya da tek `languageId` metni kabul edilir.
        let mut languages = str_list(s.get("languages"), "languages")?;
        if let Some(id) = s.get("languageId").and_then(Value::as_str) {
            if !id.trim().is_empty() && !languages.iter().any(|l| l == id.trim()) {
                languages.push(id.trim().to_string());
            }
        }
        if languages.is_empty() {
            return Err(format!("{n}. sunucuda `languages` (veya `languageId`) boş"));
        }
        let name = s
            .get("name")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|c| !c.is_empty())
            .unwrap_or(&command)
            .to_string();
        out.push(LspServerConfig {
            name,
            command,
            args: str_list(s.get("args"), "args")?,
            languages,
        });
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_a_server_with_defaults() {
        let c = parse_config(
            r#"{"servers":[{"command":"rust-analyzer","languages":["rust"]},
                           {"name":"pyright","command":"pyright-langserver",
                            "args":["--stdio"],"languages":["python"]}]}"#,
        )
        .unwrap();
        assert_eq!(c.len(), 2);
        assert_eq!(c[0].name, "rust-analyzer", "ad yoksa komut kullanılır");
        assert!(c[0].args.is_empty());
        assert_eq!(c[1].args, ["--stdio"]);
        assert_eq!(c[1].languages, ["python"]);
    }

    #[test]
    fn accepts_single_server_object_with_language_id() {
        let c = parse_config(
            r#"{"server":{"command":"rust-analyzer","args":[],
                "languageId":"rust","fileExtensions":[".rs"]}}"#,
        )
        .unwrap();
        assert_eq!(c.len(), 1);
        assert_eq!(c[0].name, "rust-analyzer");
        assert_eq!(c[0].languages, ["rust"]);
    }

    #[test]
    fn disabled_servers_are_skipped() {
        let c =
            parse_config(r#"{"servers":[{"command":"x","languages":["rust"],"enabled":false}]}"#)
                .unwrap();
        assert!(c.is_empty());
    }

    #[test]
    fn rejects_bad_input_with_turkish_messages() {
        assert!(parse_config("{").unwrap_err().contains("okunamadı"));
        assert!(parse_config("{}").unwrap_err().contains("servers"));
        assert!(parse_config(r#"{"server":"x"}"#)
            .unwrap_err()
            .contains("server"));
        assert!(parse_config(r#"{"servers":[{"languages":["rust"]}]}"#)
            .unwrap_err()
            .contains("command"));
        assert!(parse_config(r#"{"servers":[{"command":"x"}]}"#)
            .unwrap_err()
            .contains("languages"));
        assert!(
            parse_config(r#"{"servers":[{"command":"x","languages":"rust"}]}"#)
                .unwrap_err()
                .contains("dizi")
        );
        assert!(
            parse_config(r#"{"servers":[{"command":"  ","languages":["rust"]}]}"#)
                .unwrap_err()
                .contains("command")
        );
    }

    #[test]
    fn caps_the_number_of_servers() {
        let one = r#"{"command":"x","languages":["rust"]}"#;
        let many = [one; MAX_SERVERS + 1].join(",");
        assert!(parse_config(&format!(r#"{{"servers":[{many}]}}"#))
            .unwrap_err()
            .contains("en fazla"));
    }
}
