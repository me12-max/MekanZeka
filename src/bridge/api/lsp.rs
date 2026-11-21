// ============================================================
// bridge/api/lsp.rs
//
// Dil sunucusu kaydı (Faz 5c). `.yoza/lsp.json` depodan gelebilir ve komut
// çalıştırır; bu yüzden hiçbir sunucu otomatik başlamaz: arayüz önce
// `lsp_config_preview` ile komutları gösterip kullanıcıdan onay alır, sonra
// `lsp_start` çağırır. Mantık `mekanzeka_workspace::Workspace` içindedir.
// ============================================================

use std::sync::Arc;

use mekanzeka_workspace::{LSP_CONFIG_PATH, Workspace, parse_lsp_config};

use crate::bridge::api::error::require_runtime;
use crate::bridge::files::friendly_error;
use crate::bridge::types::{LspCompletionDto, LspConfigDto, LspLocationDto, LspStartDto};

fn ws() -> Result<Arc<Workspace>, String> {
    let rt = require_runtime()?;
    rt.workspace
        .clone()
        .ok_or_else(|| "Çalışma alanı açılamadı.".to_string())
}

/// Yapılandırmadaki (etkin) sunucular; hiçbir şey çalıştırmaz. Dosya yoksa boş.
pub fn lsp_config_preview() -> Result<Vec<LspConfigDto>, String> {
    let ws = ws()?;
    let path = ws.root().join(LSP_CONFIG_PATH);
    let text = match std::fs::read_to_string(&path) {
        Ok(t) => t,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(e) => return Err(format!("{LSP_CONFIG_PATH} okunamadı: {e}")),
    };
    let cfgs = parse_lsp_config(&text)?;
    Ok(cfgs
        .into_iter()
        .map(|c| LspConfigDto {
            command_line: std::iter::once(c.command.as_str())
                .chain(c.args.iter().map(String::as_str))
                .collect::<Vec<_>>()
                .join(" "),
            name: c.name,
            languages: c.languages,
        })
        .collect())
}

/// Sunucuları başlatır (öncekileri kapatır). YALNIZCA kullanıcı onayından sonra.
/// Başlatma bloklayıcıdır (en fazla ~30 sn/sunucu) — Dart tarafında asenkron çağrılır.
pub fn lsp_start() -> Result<Vec<LspStartDto>, String> {
    let ws = ws()?;
    Ok(ws
        .start_language_servers()
        .into_iter()
        .map(|r| LspStartDto {
            name: r.name,
            ok: r.ok,
            detail: r.detail,
        })
        .collect())
}

/// Çalışan dil sunucularını kapatır.
pub fn lsp_stop() -> Result<(), String> {
    ws()?.stop_language_servers();
    Ok(())
}

/// Çalışan dil sunucusu sayısı.
pub fn lsp_running_count() -> Result<u32, String> {
    Ok(ws()?.language_server_count() as u32)
}

/// 1 tabanlı editör konumunu LSP'nin 0 tabanlısına çevirir.
fn zero_based(v: u32) -> u32 {
    v.saturating_sub(1)
}

/// İmleç altındaki sembolün bilgisi. `content` kaydedilmemiş editör metnidir;
/// sunucuya önce o bildirilir. Sunucu yoksa `None`. `line`/`column` 1 tabanlı.
pub fn lsp_hover(
    path: String,
    content: String,
    line: u32,
    column: u32,
) -> Result<Option<String>, String> {
    ws()?
        .lsp_hover(&path, &content, zero_based(line), zero_based(column))
        .map_err(friendly_error)
}

/// Tanım konumları (1 tabanlı). Sunucu yoksa boş.
pub fn lsp_definition(
    path: String,
    content: String,
    line: u32,
    column: u32,
) -> Result<Vec<LspLocationDto>, String> {
    let locs = ws()?
        .lsp_definition(&path, &content, zero_based(line), zero_based(column))
        .map_err(friendly_error)?;
    Ok(locs
        .into_iter()
        .map(|(p, r)| LspLocationDto {
            path: p,
            line: r.start_line,
            column: r.start_column,
            end_line: r.end_line,
            end_column: r.end_column,
        })
        .collect())
}

/// Tamamlama önerileri (en fazla 50). Sunucu yoksa boş.
pub fn lsp_completion(
    path: String,
    content: String,
    line: u32,
    column: u32,
) -> Result<Vec<LspCompletionDto>, String> {
    let items = ws()?
        .lsp_completion(&path, &content, zero_based(line), zero_based(column))
        .map_err(friendly_error)?;
    Ok(items
        .into_iter()
        .take(50)
        .map(|i| LspCompletionDto {
            label: i.label,
            detail: i.detail,
            insert_text: i.insert_text,
        })
        .collect())
}

#[cfg(test)]
mod tests {
    use super::zero_based;

    #[test]
    fn positions_convert_to_zero_based_without_underflow() {
        assert_eq!(zero_based(1), 0);
        assert_eq!(zero_based(5), 4);
        assert_eq!(zero_based(0), 0);
    }
}
