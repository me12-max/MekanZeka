// ============================================================
// src/security/terminal_limits.rs
//
// Terminal kaynak limitlerinin politika dosyasından yapılandırılması.
//
// `MEKANZEKA_TERMINAL_LIMITS=/yol/limits.json` varsa okunur; yoksa yerleşik
// varsayılanlar (crate varsayılanları) kullanılır. Komut politikasıyla aynı
// ilke: HATA ASLA LİMİTİ GEVŞETMEZ — dosya bozuksa/geçersizse TAMAMI
// reddedilir ve varsayılanlara dönülür (kısmi uygulama yok).
//
// Güvenlik kuralları:
//   - 0 geçersizdir (crate'te 0 = "sınırsız"; yapılandırma yoluyla sınırsızlık
//     açılamaz).
//   - Her alanın SERT bir tavanı vardır; dosya tavanı aşamaz.
//   - Bilinmeyen alan → hata (yazım hatası sessizce yok sayılmaz).
//   - CPU / adres alanı limitleri yalnız Linux/Android'de uygulanır; diğer
//     platformlarda bu alanlar uyarıyla ATLANIR (aynı dosya platformlar arası
//     paylaşılabilsin diye). Crate ise desteklenmeyen limiti yine açık hatayla
//     reddeder; burada o durum hiç oluşmaz.
// ============================================================

use std::path::Path;
use std::time::Duration;

use mekanzeka_terminal::{ExecutionLimits, ManagerLimits, PtyLimits};
use serde::Deserialize;
use tracing::warn;

pub const LIMITS_ENV: &str = "MEKANZEKA_TERMINAL_LIMITS";

// Sert tavanlar.
const MAX_SESSIONS_CEIL: usize = 256;
const MAX_PTYS_CEIL: usize = 64;
const MAX_RUN_OUTPUT_CEIL: usize = 64 * 1024 * 1024;
const MAX_BUFFER_CEIL: usize = 64 * 1024 * 1024;
const PTY_OUTPUT_CEIL: usize = 1024 * 1024 * 1024;
const PTY_RUNTIME_CEIL_SECS: u64 = 24 * 60 * 60;
const EXEC_TIMEOUT_CEIL_SECS: u64 = 60 * 60;
const EXEC_OUTPUT_CEIL: usize = 256 * 1024 * 1024;
const CPU_CEIL_SECS: u64 = 24 * 60 * 60;
const AS_CEIL_MIB: u64 = 1024 * 1024; // 1 TiB

/// Dosya biçimi. Tüm alanlar isteğe bağlı; verilmeyen varsayılan kalır.
#[derive(Debug, Clone, Default, Deserialize, PartialEq, Eq)]
#[serde(deny_unknown_fields, default)]
pub struct TerminalLimitsConfig {
    // Yönetici (admission / tampon)
    pub max_sessions: Option<usize>,
    pub max_ptys: Option<usize>,
    pub max_run_output_bytes: Option<usize>,
    pub max_buffer_bytes: Option<usize>,
    // PTY (etkileşimli shell)
    pub pty_max_output_bytes: Option<usize>,
    pub pty_max_runtime_secs: Option<u64>,
    pub pty_max_cpu_secs: Option<u64>,
    pub pty_max_address_space_mib: Option<u64>,
    // Tek-seferlik Execute
    pub exec_timeout_secs: Option<u64>,
    pub exec_max_output_bytes: Option<usize>,
    pub exec_max_cpu_secs: Option<u64>,
    pub exec_max_address_space_mib: Option<u64>,
}

/// Doğrulanmış, crate tipine çevrilmiş limitler.
#[derive(Debug, Clone, Default)]
pub struct TerminalLimits {
    pub manager: ManagerLimits,
    pub pty: PtyLimits,
    pub exec: ExecutionLimits,
}

fn bounded(name: &str, v: u64, ceil: u64) -> Result<u64, String> {
    if v == 0 {
        return Err(format!(
            "{name}: 0 geçersiz (sınırsızlık yapılandırmayla açılamaz)"
        ));
    }
    if v > ceil {
        return Err(format!("{name}: {v} sert tavanı ({ceil}) aşıyor"));
    }
    Ok(v)
}

fn bounded_usize(name: &str, v: usize, ceil: usize) -> Result<usize, String> {
    bounded(name, v as u64, ceil as u64).map(|x| x as usize)
}

impl TerminalLimitsConfig {
    pub fn from_json_str(s: &str) -> Result<Self, String> {
        serde_json::from_str(s).map_err(|e| format!("terminal limit dosyası geçersiz: {e}"))
    }

    /// Doğrular ve crate tiplerine çevirir. Herhangi bir ihlalde `Err`.
    pub fn into_limits(self) -> Result<TerminalLimits, String> {
        let mut out = TerminalLimits::default();

        if let Some(v) = self.max_sessions {
            out.manager.max_sessions = bounded_usize("max_sessions", v, MAX_SESSIONS_CEIL)?;
        }
        if let Some(v) = self.max_ptys {
            out.manager.max_ptys = bounded_usize("max_ptys", v, MAX_PTYS_CEIL)?;
        }
        if let Some(v) = self.max_run_output_bytes {
            out.manager.max_run_output_bytes =
                bounded_usize("max_run_output_bytes", v, MAX_RUN_OUTPUT_CEIL)?;
        }
        if let Some(v) = self.max_buffer_bytes {
            out.manager.max_buffer_bytes = bounded_usize("max_buffer_bytes", v, MAX_BUFFER_CEIL)?;
        }

        if let Some(v) = self.pty_max_output_bytes {
            out.pty = out.pty.max_output_bytes(bounded_usize(
                "pty_max_output_bytes",
                v,
                PTY_OUTPUT_CEIL,
            )?);
        }
        if let Some(v) = self.pty_max_runtime_secs {
            let secs = bounded("pty_max_runtime_secs", v, PTY_RUNTIME_CEIL_SECS)?;
            out.pty = out.pty.max_runtime(Some(Duration::from_secs(secs)));
        }

        if let Some(v) = self.exec_timeout_secs {
            let secs = bounded("exec_timeout_secs", v, EXEC_TIMEOUT_CEIL_SECS)?;
            out.exec = out.exec.timeout(Duration::from_secs(secs));
        }
        if let Some(v) = self.exec_max_output_bytes {
            let n = bounded_usize("exec_max_output_bytes", v, EXEC_OUTPUT_CEIL)?;
            out.exec = out.exec.max_output(n, n);
        }

        // CPU / adres alanı: doğrulama her platformda yapılır (dosya her yerde
        // aynı kuralla reddedilsin); uygulama yalnız Linux/Android'de.
        let pty_cpu = self
            .pty_max_cpu_secs
            .map(|v| bounded("pty_max_cpu_secs", v, CPU_CEIL_SECS))
            .transpose()?;
        let pty_as = self
            .pty_max_address_space_mib
            .map(|v| bounded("pty_max_address_space_mib", v, AS_CEIL_MIB))
            .transpose()?;
        let exec_cpu = self
            .exec_max_cpu_secs
            .map(|v| bounded("exec_max_cpu_secs", v, CPU_CEIL_SECS))
            .transpose()?;
        let exec_as = self
            .exec_max_address_space_mib
            .map(|v| bounded("exec_max_address_space_mib", v, AS_CEIL_MIB))
            .transpose()?;

        #[cfg(any(target_os = "linux", target_os = "android"))]
        {
            out.pty = out
                .pty
                .max_cpu_time(pty_cpu.map(Duration::from_secs))
                .max_address_space_bytes(pty_as.map(|m| m * 1024 * 1024));
            out.exec = out
                .exec
                .max_cpu_time(exec_cpu.map(Duration::from_secs))
                .max_address_space_bytes(exec_as.map(|m| m * 1024 * 1024));
        }
        #[cfg(not(any(target_os = "linux", target_os = "android")))]
        if pty_cpu.is_some() || pty_as.is_some() || exec_cpu.is_some() || exec_as.is_some() {
            warn!(
                "terminal limitleri: CPU/adres-alanı alanları bu platformda uygulanamaz, atlandı"
            );
        }

        Ok(out)
    }

    /// `MEKANZEKA_TERMINAL_LIMITS` dosyasını yükler. Yoksa varsayılan; bozuksa
    /// uyarıyla varsayılan (ASLA kısmi/gevşek uygulama).
    pub fn load() -> TerminalLimits {
        let Ok(path) = std::env::var(LIMITS_ENV) else {
            return TerminalLimits::default();
        };
        if path.trim().is_empty() {
            return TerminalLimits::default();
        }
        Self::load_from(Path::new(&path))
    }

    pub(crate) fn load_from(path: &Path) -> TerminalLimits {
        match std::fs::read_to_string(path)
            .map_err(|e| e.to_string())
            .and_then(|s| Self::from_json_str(&s))
            .and_then(Self::into_limits)
        {
            Ok(l) => l,
            Err(e) => {
                warn!(path = %path.display(), error = %e,
                    "terminal limit dosyası yüklenemedi; yerleşik varsayılanlar kullanılıyor");
                TerminalLimits::default()
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn parse(s: &str) -> Result<TerminalLimits, String> {
        TerminalLimitsConfig::from_json_str(s).and_then(TerminalLimitsConfig::into_limits)
    }

    #[test]
    fn empty_object_keeps_defaults() {
        let l = parse("{}").unwrap();
        let d = TerminalLimits::default();
        assert_eq!(l.manager.max_ptys, d.manager.max_ptys);
        assert_eq!(l.pty.max_output_bytes, d.pty.max_output_bytes);
        assert_eq!(l.exec.timeout, d.exec.timeout);
    }

    #[test]
    fn values_are_applied() {
        let l = parse(
            r#"{"max_ptys":2,"max_sessions":8,"pty_max_runtime_secs":600,
                "pty_max_output_bytes":1048576,"exec_timeout_secs":30,
                "exec_max_output_bytes":65536}"#,
        )
        .unwrap();
        assert_eq!(l.manager.max_ptys, 2);
        assert_eq!(l.manager.max_sessions, 8);
        assert_eq!(l.pty.max_runtime, Some(Duration::from_secs(600)));
        assert_eq!(l.pty.max_output_bytes, 1_048_576);
        assert_eq!(l.exec.timeout, Some(Duration::from_secs(30)));
        assert_eq!(l.exec.max_stdout_bytes, 65_536);
        assert_eq!(l.exec.max_stderr_bytes, 65_536);
    }

    #[test]
    fn zero_is_rejected_not_unlimited() {
        for j in [
            r#"{"max_ptys":0}"#,
            r#"{"max_sessions":0}"#,
            r#"{"exec_timeout_secs":0}"#,
            r#"{"pty_max_runtime_secs":0}"#,
            r#"{"pty_max_cpu_secs":0}"#,
        ] {
            let e = parse(j).unwrap_err();
            assert!(e.contains("0 geçersiz"), "{j}: {e}");
        }
    }

    #[test]
    fn above_hard_ceiling_is_rejected() {
        assert!(parse(r#"{"max_ptys":65}"#).is_err());
        assert!(parse(r#"{"pty_max_runtime_secs":86401}"#).is_err());
        assert!(parse(r#"{"exec_timeout_secs":3601}"#).is_err());
    }

    #[test]
    fn unknown_field_is_rejected() {
        let e = parse(r#"{"max_pty":2}"#).unwrap_err();
        assert!(e.contains("geçersiz"), "{e}");
    }

    #[cfg(any(target_os = "linux", target_os = "android"))]
    #[test]
    fn cpu_and_address_space_applied_on_linux() {
        let l = parse(
            r#"{"pty_max_cpu_secs":60,"pty_max_address_space_mib":16384,
                "exec_max_cpu_secs":10,"exec_max_address_space_mib":8192}"#,
        )
        .unwrap();
        assert_eq!(l.pty.max_cpu_time, Some(Duration::from_secs(60)));
        assert_eq!(l.pty.max_address_space_bytes, Some(16384 * 1024 * 1024));
        assert_eq!(l.exec.max_cpu_time, Some(Duration::from_secs(10)));
        assert_eq!(l.exec.max_address_space_bytes, Some(8192 * 1024 * 1024));
    }

    #[test]
    fn broken_file_falls_back_to_defaults_entirely() {
        let dir = std::env::temp_dir().join(format!("aeth-limits-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        // Biri geçerli, biri geçersiz → TAMAMI reddedilir (kısmi uygulama yok).
        let f = dir.join("bad.json");
        std::fs::write(&f, r#"{"max_ptys":2,"max_sessions":0}"#).unwrap();
        let l = TerminalLimitsConfig::load_from(&f);
        assert_eq!(l.manager.max_ptys, ManagerLimits::default().max_ptys);

        let missing = TerminalLimitsConfig::load_from(&dir.join("yok.json"));
        assert_eq!(missing.manager.max_ptys, ManagerLimits::default().max_ptys);

        let ok = dir.join("ok.json");
        std::fs::write(&ok, r#"{"max_ptys":3}"#).unwrap();
        assert_eq!(TerminalLimitsConfig::load_from(&ok).manager.max_ptys, 3);
        let _ = std::fs::remove_dir_all(&dir);
    }
}
