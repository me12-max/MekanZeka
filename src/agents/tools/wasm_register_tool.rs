// ============================================================
// src/agents/tools/wasm_register_tool.rs
//
// `wasm_register`: çalışma alanındaki bir .wasm dosyasını modül
// deposuna kaydeder ve SHA-256 hash'ini döndürür. `task_submit`
// bu hash'i ister; sohbete eklenen dosya (attachments/…) yalnızca
// çalışma alanına yazılır, kayıt bu araçla yapılır.
//
// Capability: TaskExecution. Risk: High (onay gerekir).
// Güvenlik: yol çalışma alanı kökünün altında kalmalı (mutlak yol,
// `..` ve sembolik bağ kaçışı reddedilir), `\0asm` sihirli baytı ve
// boyut sınırı denetlenir.
// ============================================================

use std::path::{Component, Path, PathBuf};
use std::sync::Arc;

use async_trait::async_trait;

use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};
use crate::types::capability::AgentCapability;
use crate::wasm::module_store::ModuleStore;

/// Tek modül için üst sınır (ModuleStore'un kendi sınırına ek).
const MAX_MODULE_BYTES: u64 = 16 * 1024 * 1024;
const WASM_MAGIC: &[u8; 4] = b"\0asm";

pub struct WasmRegisterTool {
    store: Arc<ModuleStore>,
    workspace_dir: PathBuf,
    modules_dir: PathBuf,
}

impl WasmRegisterTool {
    pub fn new(
        store: Arc<ModuleStore>,
        workspace_dir: impl Into<PathBuf>,
        modules_dir: impl Into<PathBuf>,
    ) -> Self {
        Self {
            store,
            workspace_dir: workspace_dir.into(),
            modules_dir: modules_dir.into(),
        }
    }
}

/// Göreli, kök altında kalan bir yol mu? (sözdizimsel ön kontrol)
fn is_safe_relative(path: &str) -> bool {
    let p = Path::new(path.trim());
    !path.trim().is_empty()
        && !p.is_absolute()
        && p.components()
            .all(|c| matches!(c, Component::Normal(_) | Component::CurDir))
}

/// Dosya içeriğini kaydet: sihirli bayt + boyut denetimi.
fn register_bytes(
    store: &ModuleStore,
    modules_dir: &Path,
    bytes: Vec<u8>,
) -> Result<String, String> {
    if bytes.len() < WASM_MAGIC.len() || &bytes[..4] != WASM_MAGIC {
        return Err("Dosya geçerli bir WASM binary'si değil (\\0asm başlığı yok)".into());
    }
    let hash = store
        .store(bytes.clone())
        .map_err(|e| format!("Modül kaydedilemedi: {e}"))?;
    let hex = ModuleStore::hash_to_hex(&hash);
    // Yeniden başlatmada geri yüklenmesi için diske de yaz (başarısızlık ölümcül değil).
    let target = modules_dir.join(format!("{hex}.wasm"));
    if let Err(e) = std::fs::write(&target, &bytes) {
        tracing::warn!(path = %target.display(), err = %e, "WASM diske yazılamadı");
    }
    Ok(hex)
}

// ── Export listesi (bağımlılıksız, panik etmeyen minimal çözümleyici) ──

fn leb_u32(b: &[u8], i: &mut usize) -> Option<u32> {
    let mut result: u64 = 0;
    let mut shift = 0u32;
    loop {
        let byte = *b.get(*i)?;
        *i += 1;
        result |= u64::from(byte & 0x7f) << shift;
        if byte & 0x80 == 0 {
            return u32::try_from(result).ok();
        }
        shift += 7;
        if shift > 35 {
            return None;
        }
    }
}

fn val_name(b: u8) -> &'static str {
    match b {
        0x7f => "i32",
        0x7e => "i64",
        0x7d => "f32",
        0x7c => "f64",
        _ => "?",
    }
}

/// Çalıştırıcı bu imzayı çağırabilir mi? (parametreler hep i32 ya da hep i64,
/// en çok 4; dönüş yok | i32 | i64)
fn is_callable(params: &[u8], results: &[u8]) -> bool {
    let params_ok = params.len() <= 4
        && (params.iter().all(|&p| p == 0x7f) || params.iter().all(|&p| p == 0x7e));
    let results_ok = match results {
        [] => true,
        [r] => *r == 0x7f || *r == 0x7e,
        _ => false,
    };
    params_ok && results_ok
}

/// "add(i32,i32)->i32 ✓" biçiminde fonksiyon export'ları (en çok 12).
fn describe_exports(bytes: &[u8]) -> String {
    describe_exports_inner(bytes).unwrap_or_default()
}

fn describe_exports_inner(b: &[u8]) -> Option<String> {
    let mut i = 8usize; // \0asm + sürüm
    let mut types: Vec<(Vec<u8>, Vec<u8>)> = Vec::new();
    let mut func_types: Vec<u32> = Vec::new();
    let mut imported_funcs = 0u32;
    let mut exports: Vec<(String, u8, u32)> = Vec::new();
    while i < b.len() {
        let id = *b.get(i)?;
        i += 1;
        let size = leb_u32(b, &mut i)? as usize;
        let end = i.checked_add(size)?;
        if end > b.len() {
            return None;
        }
        let mut j = i;
        match id {
            1 => {
                let n = leb_u32(b, &mut j)?;
                for _ in 0..n {
                    if *b.get(j)? != 0x60 {
                        return None;
                    }
                    j += 1;
                    let pc = leb_u32(b, &mut j)? as usize;
                    let params = b.get(j..j.checked_add(pc)?)?.to_vec();
                    j += pc;
                    let rc = leb_u32(b, &mut j)? as usize;
                    let results = b.get(j..j.checked_add(rc)?)?.to_vec();
                    j += rc;
                    types.push((params, results));
                }
            }
            2 => {
                let n = leb_u32(b, &mut j)?;
                for _ in 0..n {
                    for _ in 0..2 {
                        let l = leb_u32(b, &mut j)? as usize;
                        j = j.checked_add(l)?;
                    }
                    let kind = *b.get(j)?;
                    j += 1;
                    match kind {
                        0 => {
                            leb_u32(b, &mut j)?;
                            imported_funcs += 1;
                        }
                        // Diğer import türlerinde boyut çözümü gerekir; listeyi bırak.
                        _ => return None,
                    }
                }
            }
            3 => {
                let n = leb_u32(b, &mut j)?;
                for _ in 0..n {
                    func_types.push(leb_u32(b, &mut j)?);
                }
            }
            7 => {
                let n = leb_u32(b, &mut j)?;
                for _ in 0..n {
                    let l = leb_u32(b, &mut j)? as usize;
                    let name = String::from_utf8_lossy(b.get(j..j.checked_add(l)?)?).into_owned();
                    j += l;
                    let kind = *b.get(j)?;
                    j += 1;
                    let idx = leb_u32(b, &mut j)?;
                    exports.push((name, kind, idx));
                }
            }
            _ => {}
        }
        i = end;
    }
    let mut out = Vec::new();
    for (name, kind, idx) in exports.into_iter().filter(|e| e.1 == 0).take(12) {
        let sig = idx
            .checked_sub(imported_funcs)
            .and_then(|k| func_types.get(k as usize))
            .and_then(|t| types.get(*t as usize));
        let Some((params, results)) = sig else {
            let _ = kind;
            out.push(format!("{name}(?)"));
            continue;
        };
        let p: Vec<&str> = params.iter().map(|&x| val_name(x)).collect();
        let r: Vec<&str> = results.iter().map(|&x| val_name(x)).collect();
        let ret = if r.is_empty() {
            String::new()
        } else {
            format!("->{}", r.join(","))
        };
        let mark = if is_callable(params, results) {
            "✓"
        } else {
            "✗"
        };
        out.push(format!("{name}({}){ret} {mark}", p.join(",")));
    }
    Some(out.join(", "))
}

#[async_trait]
impl AgentTool for WasmRegisterTool {
    fn name(&self) -> &'static str {
        "wasm_register"
    }

    fn description(&self) -> &'static str {
        "Çalışma alanındaki bir .wasm dosyasını modül deposuna kaydeder ve modül hash'ini (64 hex) döndürür. Argümanlar: [çalışma_alanı_göreli_yol], örn. attachments/release.wasm. task_submit için önce bunu çağır. Çıktıdaki exports listesi ✓ işaretli fonksiyonlar çalıştırılabilir."
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(AgentCapability::TaskExecution)
    }

    fn risk_level(&self) -> RiskLevel {
        RiskLevel::High
    }

    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        let path = arguments.first().map(|s| s.as_str()).unwrap_or("");
        if !is_safe_relative(path) {
            return Some(CallVerdict::Deny {
                reason: "wasm_register: çalışma alanına göreli, '..' içermeyen bir yol gerekli"
                    .into(),
            });
        }
        Some(CallVerdict::Ask {
            reason: "wasm_register yüksek risk — onay gerekli".into(),
        })
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        let rel = arguments
            .first()
            .map(|s| s.trim().to_string())
            .unwrap_or_default();
        if !is_safe_relative(&rel) {
            return Err("wasm_register: geçersiz yol".into());
        }
        let store = self.store.clone();
        let root = self.workspace_dir.clone();
        let modules_dir = self.modules_dir.clone();
        tokio::task::spawn_blocking(move || {
            let root = root
                .canonicalize()
                .map_err(|e| format!("Çalışma alanı çözülemedi: {e}"))?;
            let full = root
                .join(&rel)
                .canonicalize()
                .map_err(|_| format!("Dosya bulunamadı: {rel}"))?;
            // Sembolik bağ kaçışına karşı: çözülmüş yol kökün altında olmalı.
            if !full.starts_with(&root) {
                return Err("wasm_register: yol çalışma alanı dışına çıkıyor".to_string());
            }
            let meta = std::fs::metadata(&full).map_err(|e| format!("Okunamadı: {e}"))?;
            if !meta.is_file() {
                return Err(format!("Bir dosya değil: {rel}"));
            }
            if meta.len() > MAX_MODULE_BYTES {
                return Err(format!(
                    "Modül çok büyük ({} bayt, sınır {MAX_MODULE_BYTES})",
                    meta.len()
                ));
            }
            let bytes = std::fs::read(&full).map_err(|e| format!("Okunamadı: {e}"))?;
            let size = bytes.len();
            let exports = describe_exports(&bytes);
            let hash = register_bytes(&store, &modules_dir, bytes)?;
            Ok(format!(
                "hash={hash} size={size} exports=[{exports}] (✓ çalıştırılabilir; task_submit giriş noktası: ad veya ad(2,3))"
            ))
        })
        .await
        .map_err(|e| format!("wasm_register görevi çöktü: {e}"))?
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn relative_path_check() {
        assert!(is_safe_relative("attachments/release.wasm"));
        assert!(is_safe_relative("./a.wasm"));
        assert!(!is_safe_relative(""));
        assert!(!is_safe_relative("   "));
        assert!(!is_safe_relative("/etc/passwd"));
        assert!(!is_safe_relative("../x.wasm"));
        assert!(!is_safe_relative("a/../../x.wasm"));
    }

    #[test]
    fn rejects_non_wasm_bytes() {
        let store = ModuleStore::new();
        let dir = std::env::temp_dir();
        assert!(register_bytes(&store, &dir, b"merhaba".to_vec()).is_err());
        assert!(register_bytes(&store, &dir, vec![]).is_err());
    }

    #[test]
    fn registers_minimal_module_and_returns_hash() {
        let store = ModuleStore::new();
        let dir = std::env::temp_dir();
        // En küçük geçerli başlık: \0asm + version 1
        let bytes = vec![0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00];
        let hex = register_bytes(&store, &dir, bytes.clone()).unwrap();
        assert_eq!(hex.len(), 64);
        let h = ModuleStore::hex_to_hash(&hex).unwrap();
        assert!(store.contains(&h));
        // idempotent
        assert_eq!(register_bytes(&store, &dir, bytes).unwrap(), hex);
        let _ = std::fs::remove_file(dir.join(format!("{hex}.wasm")));
    }

    #[test]
    fn describes_add_export_from_real_module() {
        // (module (func (export "add") (param i32 i32) (result i32) local.get 0 local.get 1 i32.add))
        let bytes: Vec<u8> = vec![
            0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00, // başlık
            0x01, 0x07, 0x01, 0x60, 0x02, 0x7f, 0x7f, 0x01, 0x7f, // type
            0x03, 0x02, 0x01, 0x00, // function
            0x07, 0x07, 0x01, 0x03, b'a', b'd', b'd', 0x00, 0x00, // export
            0x0a, 0x09, 0x01, 0x07, 0x00, 0x20, 0x00, 0x20, 0x01, 0x6a, 0x0b, // code
        ];
        assert_eq!(describe_exports(&bytes), "add(i32,i32)->i32 ✓");
    }

    #[test]
    fn describe_exports_never_panics_on_garbage() {
        assert_eq!(describe_exports(&[]), "");
        assert_eq!(
            describe_exports(&[0, 1, 2, 3, 4, 5, 6, 7, 8, 0xff, 0xff]),
            ""
        );
    }

    #[test]
    fn callable_signatures() {
        assert!(is_callable(&[], &[]));
        assert!(is_callable(&[0x7f, 0x7f], &[0x7f]));
        assert!(is_callable(&[0x7e], &[0x7e]));
        assert!(!is_callable(&[0x7f, 0x7e], &[0x7f]));
        assert!(!is_callable(&[0x7d], &[]));
    }
}
