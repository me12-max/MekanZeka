// ============================================================
// src/agents/user_terminal.rs
//
// Faz 2 — Kullanıcı Terminali: kullanıcının KENDİ yazdığı tek satırlık
// komut, agent'larla AYNI politika motorundan (security::command_policy)
// geçer.
//
//   Deny  → reddedilir, çalışmaz (örn. `sh -c ...`, `rm -rf /`)
//   Allow → doğrudan çalışır (örn. `ls`, `git status`)
//   Ask   → `confirmed == true` verilmedikçe ÇALIŞMAZ. Onay kutusu
//           Flutter tarafındadır; Rust yine de kendi başına zorlar
//           (UI atlansa bile onaysız Ask komutu çalışmaz).
//
// Execute yolu (run): Shell YOK — argv ayrıştırma, meta düz argüman.
// OpenShell yolu (shell_*): desktop-only; tool_name = "terminal.shell";
// meta agent yolunda reddedilir; Execute kadar güvenli değildir.
//
// Her çalıştırma denetim izine yazılır (agent_id = nil UUID →
// "kullanıcı terminali"; execution_id = komut başına yeni UUID).
// ============================================================

use uuid::Uuid;

use crate::agents::terminal_tool::{TerminalAgentTool, TerminalFailure};
use crate::logging::audit::{AuditEventKind, AuditLog, summarize_output};
use crate::types::agent_tool::{AgentTool, CallVerdict};
use mekanzeka_terminal::SessionId;

/// Kullanıcı terminalinin denetim izindeki sabit agent kimliği.
pub const USER_TERMINAL_AGENT_ID: Uuid = Uuid::nil();

/// Arayüze dönen çıktının üst sınırı (karakter). Uzun çıktı kırpılır.
pub const MAX_OUTPUT_CHARS: usize = 20_000;

/// Tek satırı argv'ye böler. Tek/çift tırnak ve `\` kaçışı desteklenir.
/// Tırnak içinde boşluk korunur; boş tırnak (`""`) boş argüman üretir.
/// Kapanmamış tırnak → hata (yarım komutu sessizce çalıştırmak yerine).
pub fn split_command_line(line: &str) -> Result<Vec<String>, String> {
    let mut args: Vec<String> = Vec::new();
    let mut cur = String::new();
    let mut started = false; // "" gibi boş argümanı ayırt etmek için
    let mut single = false;
    let mut double = false;
    let mut chars = line.chars().peekable();

    while let Some(c) = chars.next() {
        if single {
            if c == '\'' {
                single = false;
            } else {
                cur.push(c);
            }
            continue;
        }
        if double {
            match c {
                '"' => double = false,
                '\\' => match chars.peek().copied() {
                    Some(n @ ('"' | '\\')) => {
                        cur.push(n);
                        chars.next();
                    }
                    _ => cur.push('\\'),
                },
                _ => cur.push(c),
            }
            continue;
        }
        match c {
            '\'' => {
                single = true;
                started = true;
            }
            '"' => {
                double = true;
                started = true;
            }
            '\\' => match chars.next() {
                Some(n) => {
                    cur.push(n);
                    started = true;
                }
                None => {
                    cur.push('\\');
                    started = true;
                }
            },
            c if c.is_whitespace() => {
                if started {
                    args.push(std::mem::take(&mut cur));
                    started = false;
                }
            }
            c => {
                cur.push(c);
                started = true;
            }
        }
    }

    if single || double {
        return Err("kapanmamış tırnak: komutu tamamlayıp tekrar dene".to_string());
    }
    if started {
        args.push(cur);
    }
    Ok(args)
}

/// `check` sonucu: ayrıştırılmış argv + politika kararı.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CheckResult {
    pub argv: Vec<String>,
    pub verdict: CallVerdict,
}

/// Komutu ÇALIŞTIRMADAN ayrıştırır ve politikaya sorar.
pub fn check(tool: &TerminalAgentTool, line: &str) -> Result<CheckResult, String> {
    let argv = split_command_line(line)?;
    if argv.is_empty() {
        return Err("komut boş".to_string());
    }
    let verdict = tool.assess_call(&argv).unwrap_or_else(|| CallVerdict::Ask {
        reason: "politika kararı yok — insan onayı gerekli".to_string(),
    });
    Ok(CheckResult { argv, verdict })
}

/// Çalıştırma sonucu.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RunResult {
    /// Komut 0 koduyla bitti mi?
    pub success: bool,
    /// Başarıda stdout; başarısızlıkta çıkış kodu + stderr.
    pub output: String,
    /// Çıktı `MAX_OUTPUT_CHARS`'a kırpıldı mı?
    pub truncated: bool,
}

fn clip_output(s: String) -> (String, bool) {
    if s.chars().count() <= MAX_OUTPUT_CHARS {
        return (s, false);
    }
    (s.chars().take(MAX_OUTPUT_CHARS).collect(), true)
}

/// Komutu politikaya göre çalıştırır ve denetim izine yazar.
///
/// - Deny → `Err` (çalışmaz, iz bırakır)
/// - Ask ve `confirmed == false` → `Err` (çalışmaz, iz bırakmaz: henüz
///   karar verilmedi; UI onay sorup `confirmed: true` ile tekrar çağırır)
/// - Allow, ya da Ask + `confirmed` → çalışır
pub async fn run(
    tool: &TerminalAgentTool,
    audit: &AuditLog,
    line: &str,
    confirmed: bool,
) -> Result<RunResult, String> {
    let CheckResult { argv, verdict } = check(tool, line)?;
    let execution_id = Uuid::new_v4();

    let (decision, reason) = match &verdict {
        CallVerdict::Allow => ("allow", None),
        CallVerdict::Ask { reason } => ("requires_approval", Some(reason.clone())),
        CallVerdict::Deny { reason } => ("deny", Some(reason.clone())),
    };

    match &verdict {
        CallVerdict::Deny { reason } => {
            audit.record(
                USER_TERMINAL_AGENT_ID,
                execution_id,
                AuditEventKind::GovernorDecision {
                    tool_name: "terminal".to_string(),
                    decision: decision.to_string(),
                    reason: Some(reason.clone()),
                    arguments: argv,
                },
            );
            return Err(format!("reddedildi: {reason}"));
        }
        CallVerdict::Ask { reason } if !confirmed => {
            return Err(format!("onay gerekli: {reason}"));
        }
        _ => {}
    }

    audit.record(
        USER_TERMINAL_AGENT_ID,
        execution_id,
        AuditEventKind::GovernorDecision {
            tool_name: "terminal".to_string(),
            decision: decision.to_string(),
            reason,
            arguments: argv.clone(),
        },
    );

    let typed = tool.invoke_typed(argv.clone()).await;
    if let Err(f) = &typed {
        record_limit(audit, execution_id, "terminal", f);
    }
    let result = typed.map_err(|f| f.message);

    let (success, text, error, summary) = match result {
        Ok(out) => {
            let summary = summarize_output(&out);
            (true, out, None, Some(summary))
        }
        Err(e) => (false, e.clone(), Some(e), None),
    };

    audit.record(
        USER_TERMINAL_AGENT_ID,
        execution_id,
        AuditEventKind::ToolInvoked {
            tool_name: "terminal".to_string(),
            success,
            error,
            arguments: argv,
            output: summary,
        },
    );

    let (output, truncated) = clip_output(text);
    Ok(RunResult {
        success,
        output,
        truncated,
    })
}

// ── OpenShell (desktop) + audit ──────────────────────────────
//
// Execute (`run`) kadar güvenli değildir. Denetim izinde tool_name =
// "terminal.shell" ile ayrılır; meta reddi ve politika hâlâ
// TerminalAgentTool::assess_shell_line üzerinden zorlanır.

const SHELL_TOOL: &str = "terminal.shell";

/// Kaynak-sınırı ihlalini denetim izine yazar. Sınıf TİPLİDİR
/// (`TerminalAgentTool::*_typed` → `TerminalError` varyantı); metin ayrıştırılmaz.
fn record_limit(audit: &AuditLog, execution_id: Uuid, tool_name: &str, failure: &TerminalFailure) {
    if let Some(limit) = failure.limit {
        audit.record(
            USER_TERMINAL_AGENT_ID,
            execution_id,
            AuditEventKind::TerminalLimitExceeded {
                tool_name: tool_name.to_string(),
                limit: limit.as_str().to_string(),
                detail: failure.message.clone(),
            },
        );
    }
}

/// Desktop: audited PersistentShell oturumu açar.
pub async fn shell_open(tool: &TerminalAgentTool, audit: &AuditLog) -> Result<SessionId, String> {
    let execution_id = Uuid::new_v4();
    if !tool.supports_interactive() {
        let msg = "OpenShell bu ortamda yok (constrained/mobile) — git için Execute kullan";
        audit.record(
            USER_TERMINAL_AGENT_ID,
            execution_id,
            AuditEventKind::GovernorDecision {
                tool_name: SHELL_TOOL.into(),
                decision: "deny".into(),
                reason: Some(msg.into()),
                arguments: vec!["OpenShell".into()],
            },
        );
        return Err(msg.into());
    }

    audit.record(
        USER_TERMINAL_AGENT_ID,
        execution_id,
        AuditEventKind::GovernorDecision {
            tool_name: SHELL_TOOL.into(),
            decision: "allow".into(),
            reason: Some("desktop interactive shell session".into()),
            arguments: vec!["OpenShell".into()],
        },
    );

    match tool.shell_open_typed().await {
        Ok(id) => {
            audit.record(
                USER_TERMINAL_AGENT_ID,
                execution_id,
                AuditEventKind::ToolInvoked {
                    tool_name: SHELL_TOOL.into(),
                    success: true,
                    error: None,
                    arguments: vec!["OpenShell".into(), format!("session={id}")],
                    output: Some(summarize_output(&format!("session {id}"))),
                },
            );
            Ok(id)
        }
        Err(f) => {
            record_limit(audit, execution_id, SHELL_TOOL, &f);
            audit.record(
                USER_TERMINAL_AGENT_ID,
                execution_id,
                AuditEventKind::ToolInvoked {
                    tool_name: SHELL_TOOL.into(),
                    success: false,
                    error: Some(f.message.clone()),
                    arguments: vec!["OpenShell".into()],
                    output: None,
                },
            );
            Err(f.message)
        }
    }
}

/// Desktop: shell oturumunda satır çalıştırır + denetim izi.
pub async fn shell_run(
    tool: &TerminalAgentTool,
    audit: &AuditLog,
    session_id: SessionId,
    line: &str,
    idle_ms: u64,
    timeout_ms: u64,
    confirmed: bool,
) -> Result<RunResult, String> {
    let execution_id = Uuid::new_v4();
    let argv_approx: Vec<String> = line.split_whitespace().map(|s| s.to_string()).collect();

    // Politika shell_run içinde; deny/ask sonuçlarından denetim kararı türetilir.
    let typed = tool
        .shell_run_typed(session_id, line, idle_ms, timeout_ms, confirmed)
        .await;
    let limit_failure = typed.as_ref().err().cloned();
    let result = typed.map_err(|f| f.message);

    match result {
        Ok(text) => {
            audit.record(
                USER_TERMINAL_AGENT_ID,
                execution_id,
                AuditEventKind::GovernorDecision {
                    tool_name: SHELL_TOOL.into(),
                    decision: "allow".into(),
                    reason: None,
                    arguments: argv_approx.clone(),
                },
            );
            let summary = summarize_output(&text);
            audit.record(
                USER_TERMINAL_AGENT_ID,
                execution_id,
                AuditEventKind::ToolInvoked {
                    tool_name: SHELL_TOOL.into(),
                    success: true,
                    error: None,
                    arguments: argv_approx,
                    output: Some(summary),
                },
            );
            let (output, truncated) = clip_output(text);
            Ok(RunResult {
                success: true,
                output,
                truncated,
            })
        }
        Err(e) => {
            let decision = if e.starts_with("onay gerekli") {
                "requires_approval"
            } else if e.starts_with("reddedildi") || e.contains("meta") || e.contains("yasak") {
                "deny"
            } else {
                "error"
            };
            // Ask without confirm: no ToolInvoked (matches `run` behavior)
            if decision == "requires_approval" {
                return Err(e);
            }
            if let Some(f) = &limit_failure {
                record_limit(audit, execution_id, SHELL_TOOL, f);
            }
            audit.record(
                USER_TERMINAL_AGENT_ID,
                execution_id,
                AuditEventKind::GovernorDecision {
                    tool_name: SHELL_TOOL.into(),
                    decision: decision.into(),
                    reason: Some(e.clone()),
                    arguments: argv_approx.clone(),
                },
            );
            if decision != "deny" {
                audit.record(
                    USER_TERMINAL_AGENT_ID,
                    execution_id,
                    AuditEventKind::ToolInvoked {
                        tool_name: SHELL_TOOL.into(),
                        success: false,
                        error: Some(e.clone()),
                        arguments: argv_approx,
                        output: None,
                    },
                );
            } else {
                // Deny still records GovernorDecision only (like run)
            }
            Err(e)
        }
    }
}

/// Desktop: shell oturumunu kapatır + denetim izi.
pub async fn shell_close(
    tool: &TerminalAgentTool,
    audit: &AuditLog,
    session_id: SessionId,
) -> Result<(), String> {
    let execution_id = Uuid::new_v4();
    let args = vec!["CloseShell".into(), format!("session={session_id}")];
    audit.record(
        USER_TERMINAL_AGENT_ID,
        execution_id,
        AuditEventKind::GovernorDecision {
            tool_name: SHELL_TOOL.into(),
            decision: "allow".into(),
            reason: None,
            arguments: args.clone(),
        },
    );
    let result = tool.shell_close(session_id).await;
    audit.record(
        USER_TERMINAL_AGENT_ID,
        execution_id,
        AuditEventKind::ToolInvoked {
            tool_name: SHELL_TOOL.into(),
            success: result.is_ok(),
            error: result.as_ref().err().cloned(),
            arguments: args,
            output: None,
        },
    );
    result
}

/// Desktop: open → run → close, tek execution_id zinciri yerine adım adım iz.
pub async fn shell_run_once(
    tool: &TerminalAgentTool,
    audit: &AuditLog,
    line: &str,
    idle_ms: u64,
    timeout_ms: u64,
    confirmed: bool,
) -> Result<RunResult, String> {
    let id = shell_open(tool, audit).await?;
    let out = shell_run(tool, audit, id, line, idle_ms, timeout_ms, confirmed).await;
    let _ = shell_close(tool, audit, id).await;
    out
}

#[cfg(test)]
mod limit_audit_tests {
    use super::*;
    use crate::agents::terminal_tool::{LimitClass, limit_class};
    use mekanzeka_terminal::{LimitKind, SessionState, TerminalError};
    use std::time::Duration;

    fn io() -> std::io::Error {
        std::io::Error::other("x")
    }

    /// Her `TerminalError` varyantı için sınıf BİLİNÇLİ olarak sabitlenir.
    #[test]
    fn every_terminal_error_variant_has_an_explicit_class() {
        let id = mekanzeka_terminal::SessionId::from(7);
        let cases: Vec<(TerminalError, Option<LimitClass>)> = vec![
            (
                TerminalError::Timeout(Duration::from_secs(1)),
                Some(LimitClass::Timeout),
            ),
            (
                TerminalError::OutputLimitExceeded(4096),
                Some(LimitClass::Output),
            ),
            (
                TerminalError::LimitExceeded {
                    kind: LimitKind::Sessions,
                    limit: 8,
                },
                Some(LimitClass::Admission),
            ),
            (
                TerminalError::LimitExceeded {
                    kind: LimitKind::Ptys,
                    limit: 16,
                },
                Some(LimitClass::Admission),
            ),
            (TerminalError::Spawn(io()), None),
            (TerminalError::Io(io()), None),
            (TerminalError::Cancelled, None),
            (TerminalError::InvalidWorkingDirectory("/yok".into()), None),
            (TerminalError::InvalidCommand("x".into()), None),
            (TerminalError::Unsupported("x".into()), None),
            (TerminalError::UnknownSession(id), None),
            (
                TerminalError::InvalidState {
                    session: id,
                    current: SessionState::Idle,
                    expected: "running",
                },
                None,
            ),
        ];
        for (err, want) in cases {
            assert_eq!(limit_class(&err), want, "{err}");
        }
    }

    #[test]
    fn class_names_are_stable_audit_values() {
        assert_eq!(LimitClass::Timeout.as_str(), "timeout");
        assert_eq!(LimitClass::Output.as_str(), "output");
        assert_eq!(LimitClass::Admission.as_str(), "admission");
    }

    #[test]
    fn limit_violation_is_audited_from_typed_failure() {
        let audit = AuditLog::new(100);
        let f = TerminalFailure {
            limit: Some(LimitClass::Output),
            message: "çıktı çok büyük".into(),
        };
        record_limit(&audit, Uuid::new_v4(), "terminal", &f);
        let events = audit.list();
        assert_eq!(events.len(), 1);
        assert!(matches!(
            &events[0].kind,
            AuditEventKind::TerminalLimitExceeded { limit, detail, .. }
                if limit == "output" && detail == "çıktı çok büyük"
        ));
    }

    /// Metin sınıflandırmanın artık hiçbir etkisi yok: sınır sözcüğü içeren AMA
    /// tipli sınıfı olmayan bir hata denetim kaydı ÜRETMEZ.
    #[test]
    fn text_alone_never_creates_a_limit_audit_event() {
        let audit = AuditLog::new(100);
        let f = TerminalFailure {
            limit: None,
            message: "process timed out after 1s (metin taklidi)".into(),
        };
        record_limit(&audit, Uuid::new_v4(), "terminal", &f);
        assert!(audit.list().is_empty());
    }
}
