// ============================================================
// src/scripting/tool.rs
//
// ScriptTool: AgentTool trait impl.
// Agent, bir script'i araç olarak çağırabilir.
//
// AgentRuntime::invoke_best_tool() →
//   tool.name() == step.name → tool.invoke() →
//   ScriptEngine::run() → output String
// ============================================================

use std::collections::HashMap;
use std::sync::{Arc, Mutex, OnceLock};

use async_trait::async_trait;
use tracing::warn;

use crate::agents::tools::AgentTool;
use crate::scripting::definition::ScriptDefinition;
use crate::scripting::engine::ScriptEngine;

/// `AgentTool::name/description` `&'static str` ister. Her çağrıda `Box::leak`
/// yapmak (eski davranış) süresiz bellek büyütürdü; aynı metin için tek bir
/// sızıntı yeterli — önbellek tekrar aynı referansı döndürür.
fn intern(text: &str) -> &'static str {
    static CACHE: OnceLock<Mutex<HashMap<String, &'static str>>> = OnceLock::new();
    let mut map = CACHE
        .get_or_init(|| Mutex::new(HashMap::new()))
        .lock()
        .unwrap_or_else(|e| e.into_inner());
    if let Some(s) = map.get(text).copied() {
        return s;
    }
    let leaked: &'static str = Box::leak(text.to_string().into_boxed_str());
    map.insert(text.to_string(), leaked);
    leaked
}

pub struct ScriptTool {
    script: ScriptDefinition,
    engine: Arc<ScriptEngine>,
}

impl ScriptTool {
    pub fn new(script: ScriptDefinition, engine: Arc<ScriptEngine>) -> Self {
        Self { script, engine }
    }
}

#[async_trait]
impl AgentTool for ScriptTool {
    fn name(&self) -> &'static str {
        // AgentTool trait'i &'static str bekliyor; aynı isim için tek sızıntı.
        intern(&self.script.name)
    }

    /// Planlayıcıya aracın ne yaptığını ve ARGÜMAN SÖZLEŞMESİNİ söyler. Boş
    /// açıklama AI'yi tahmine zorluyordu. Betik girişi argümansızdır: verilen
    /// argümanlar yok sayılır (host ABI'si henüz yok — bkz. docs/FAZ_PLANI.md).
    fn description(&self) -> &'static str {
        let what = self
            .script
            .description
            .as_deref()
            .filter(|d| !d.trim().is_empty())
            .unwrap_or("Kayıtlı WASM betiğini çalıştırır");
        intern(&format!(
            "{what}. Argüman ALMAZ: arguments boş dizi ([]) olmalı; verilenler yok sayılır."
        ))
    }

    /// ScriptTool, keyfi WASM binary çalıştırır — bu yüzden agent'ın
    /// WasmExecution capability'sine sahip olması şart. Grant edilmemişse
    /// CapabilityEngine bu çağrıyı invoke()'a hiç ulaşmadan reddeder.
    fn required_capability(&self) -> Option<crate::agents::capabilities::AgentCapability> {
        Some(crate::agents::capabilities::AgentCapability::WasmExecution)
    }

    /// Keyfi WASM binary çalıştırmak, ilkesel olarak High risk —
    /// script içeriği ne yaptığını beyan etmiyor, kod sandbox içinde
    /// olsa bile davranışı önceden bilinmiyor.
    fn risk_level(&self) -> crate::types::agent_tool::RiskLevel {
        crate::types::agent_tool::RiskLevel::High
    }

    async fn invoke(&self, _args: Vec<String>) -> Result<String, String> {
        match self.engine.run(&self.script).await {
            Ok(result) => Ok(result.output_as_string()),
            Err(e) => {
                warn!(
                    script = %self.script.name,
                    error = ?e,
                    "ScriptTool invocation failed"
                );
                Err(e.to_string())
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn intern_returns_the_same_reference_for_the_same_text() {
        let a = intern("tekrarlanan-isim");
        let b = intern("tekrarlanan-isim");
        assert!(std::ptr::eq(a, b), "aynı metin tek sızıntı olmalı");
        assert_ne!(intern("baska"), a);
    }
}
