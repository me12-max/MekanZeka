//! LSP tel biçimi yardımcıları (saf işlevler; süreç/iş parçacığı yok → test edilebilir).

use super::severity_from_lsp;
use crate::error::{Result, WorkspaceError};
use crate::models::{Diagnostic, TextRange};
use serde_json::Value;
use std::io::BufRead;

/// `Content-Length` çerçeveli tek bir JSON-RPC iletisini okur.
pub(super) fn read_framed<R: BufRead>(reader: &mut R) -> Result<Value> {
    let mut content_length: Option<usize> = None;
    loop {
        let mut line = String::new();
        let n = reader
            .read_line(&mut line)
            .map_err(|e| WorkspaceError::Lsp(e.to_string()))?;
        if n == 0 {
            return Err(WorkspaceError::Lsp("server closed the stream".into()));
        }
        if line == "\r\n" || line == "\n" {
            break;
        }
        if let Some(v) = line.to_lowercase().strip_prefix("content-length:") {
            content_length = v.trim().parse().ok();
        }
    }
    let len = content_length.ok_or_else(|| WorkspaceError::Lsp("missing Content-Length".into()))?;
    let mut buf = vec![0u8; len];
    reader
        .read_exact(&mut buf)
        .map_err(|e| WorkspaceError::Lsp(e.to_string()))?;
    serde_json::from_slice(&buf).map_err(|e| WorkspaceError::Lsp(e.to_string()))
}

fn hex(b: u8) -> Option<u8> {
    match b {
        b'0'..=b'9' => Some(b - b'0'),
        b'a'..=b'f' => Some(b - b'a' + 10),
        b'A'..=b'F' => Some(b - b'A' + 10),
        _ => None,
    }
}

/// `%20` gibi yüzde kodlamalarını çözer (geçersiz diziler olduğu gibi kalır).
pub(super) fn percent_decode(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'%' && i + 2 < b.len() {
            if let (Some(h), Some(l)) = (hex(b[i + 1]), hex(b[i + 2])) {
                out.push(h * 16 + l);
                i += 3;
                continue;
            }
        }
        out.push(b[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// `file:///kök/dizin/src/a.rs` → `src/a.rs` (kök dışındaysa `None`).
pub(super) fn uri_to_rel(root: &str, uri: &str) -> Option<String> {
    let path = percent_decode(uri.strip_prefix("file://")?);
    let root = root.trim_end_matches('/');
    let rest = path.strip_prefix(root)?.strip_prefix('/')?;
    if rest.is_empty() {
        None
    } else {
        Some(rest.to_string())
    }
}

fn pos(v: &Value, key: &str) -> Option<(u32, u32)> {
    let p = v.get(key)?;
    Some((
        p.get("line")?.as_u64()? as u32,
        p.get("character")?.as_u64()? as u32,
    ))
}

/// `textDocument/publishDiagnostics` parametrelerini (göreli yol, tanılar)
/// çiftine çevirir. Konumlar LSP gibi 0 tabanlı kalır (yerleşik denetimle aynı).
pub(super) fn parse_publish_diagnostics(
    root: &str,
    params: &Value,
) -> Option<(String, Vec<Diagnostic>)> {
    let rel = uri_to_rel(root, params.get("uri")?.as_str()?)?;
    let mut out = Vec::new();
    for d in params.get("diagnostics")?.as_array()? {
        let range = d.get("range")?;
        let (sl, sc) = pos(range, "start")?;
        let (el, ec) = pos(range, "end")?;
        let severity =
            severity_from_lsp(d.get("severity").and_then(|s| s.as_i64()).unwrap_or(1) as i32);
        let code = d.get("code").map(|c| match c {
            Value::String(s) => s.clone(),
            other => other.to_string(),
        });
        out.push(Diagnostic {
            path: rel.clone(),
            range: TextRange {
                start_line: sl,
                start_column: sc,
                end_line: el,
                end_column: ec,
            },
            severity,
            code,
            source: d.get("source").and_then(|s| s.as_str()).map(String::from),
            message: d.get("message")?.as_str()?.to_string(),
        });
    }
    Some((rel, out))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::DiagnosticSeverity;
    use serde_json::json;
    use std::io::Cursor;

    fn frame(body: &str) -> Vec<u8> {
        format!("Content-Length: {}\r\n\r\n{}", body.len(), body).into_bytes()
    }

    #[test]
    fn reads_two_framed_messages_in_order() {
        let mut data = frame(r#"{"id":1}"#);
        data.extend(frame(r#"{"method":"x"}"#));
        let mut r = Cursor::new(data);
        assert_eq!(read_framed(&mut r).unwrap()["id"], 1);
        assert_eq!(read_framed(&mut r).unwrap()["method"], "x");
        assert!(read_framed(&mut r).is_err(), "akış bitince hata");
    }

    #[test]
    fn missing_content_length_is_an_error() {
        let mut r = Cursor::new(b"Foo: bar\r\n\r\n{}".to_vec());
        assert!(read_framed(&mut r).is_err());
    }

    #[test]
    fn percent_decoding() {
        assert_eq!(percent_decode("a%20b"), "a b");
        assert_eq!(percent_decode("100%"), "100%");
        assert_eq!(percent_decode("%zz"), "%zz");
        assert_eq!(percent_decode("%C3%BC"), "ü");
    }

    #[test]
    fn uri_is_made_relative_to_root() {
        assert_eq!(
            uri_to_rel("/w/proj", "file:///w/proj/src/a.rs").as_deref(),
            Some("src/a.rs")
        );
        assert_eq!(
            uri_to_rel("/w/proj/", "file:///w/proj/my%20dir/b.rs").as_deref(),
            Some("my dir/b.rs")
        );
        assert_eq!(uri_to_rel("/w/proj", "file:///elsewhere/a.rs"), None);
        assert_eq!(uri_to_rel("/w/proj", "file:///w/projX/a.rs"), None);
        assert_eq!(uri_to_rel("/w/proj", "https://x"), None);
    }

    #[test]
    fn publish_diagnostics_are_parsed_zero_based() {
        let params = json!({
            "uri": "file:///w/proj/src/a.rs",
            "diagnostics": [
                {"range": {"start": {"line": 2, "character": 4},
                           "end": {"line": 2, "character": 9}},
                 "severity": 2, "code": "E0425", "source": "rustc",
                 "message": "cannot find value"},
                {"range": {"start": {"line": 0, "character": 0},
                           "end": {"line": 0, "character": 1}},
                 "message": "no severity", "code": 7}
            ]
        });
        let (rel, d) = parse_publish_diagnostics("/w/proj", &params).unwrap();
        assert_eq!(rel, "src/a.rs");
        assert_eq!(d.len(), 2);
        assert_eq!(d[0].range.start_line, 2);
        assert_eq!(d[0].range.start_column, 4);
        assert_eq!(d[0].severity, DiagnosticSeverity::Warning);
        assert_eq!(d[0].code.as_deref(), Some("E0425"));
        assert_eq!(d[0].source.as_deref(), Some("rustc"));
        assert_eq!(d[1].severity, DiagnosticSeverity::Error);
        assert_eq!(d[1].code.as_deref(), Some("7"));
    }

    #[test]
    fn empty_publish_clears_and_foreign_uri_is_ignored() {
        let clear = json!({"uri": "file:///w/proj/a.rs", "diagnostics": []});
        let (rel, d) = parse_publish_diagnostics("/w/proj", &clear).unwrap();
        assert_eq!(rel, "a.rs");
        assert!(d.is_empty());
        let foreign = json!({"uri": "file:///x/a.rs", "diagnostics": []});
        assert!(parse_publish_diagnostics("/w/proj", &foreign).is_none());
    }
}
