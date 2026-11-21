// ============================================================
// bridge/api/terminal.rs
//
// Kullanıcı terminali: komut kontrolü ve çalıştırma.
// ============================================================

use crate::bridge::api::error::require_runtime;
use crate::bridge::types::{
    EnvironmentCapabilitiesResponse, TerminalBuiltinInfoResponse, TerminalCheckResponse,
    TerminalRunResponse, TerminalSurfaceResponse,
};

// ── Faz 2: Kullanıcı Terminali ─────────────────────────────
//
// Kullanıcının kendi yazdığı TEK SATIR komut, agent'larla aynı politika
// motorundan geçer (bkz. agents::user_terminal). İki aşamalı:
//   1) terminal_check_command  → çalıştırmadan karar (allow/ask/deny + argv)
//   2) terminal_run_command    → çalıştır; ask ise `confirmed: true` şart.
// Onay kutusu arayüzdedir ama Rust kendi başına da zorlar.

/// Kullanıcı terminali için TEK, süreç ömrü boyunca paylaşılan araç.
///
/// Neden paylaşımlı: OpenShell oturumları `TerminalSessionManager` içinde
/// yaşar. Her çağrıda yeni araç kurulursa `shell_open` ile `shell_run`
/// farklı yöneticilere düşer ve oturum "unknown session" olur.
/// Politika (`CommandPolicy::load`) bu yüzden uygulama açılışında bir kez
/// yüklenir; politika dosyası değişirse uygulama yeniden başlatılmalıdır.
fn user_terminal_tool(
    rt: &crate::bridge::state::MobileRuntime,
) -> &'static crate::agents::terminal_tool::TerminalAgentTool {
    static TOOL: std::sync::OnceLock<crate::agents::terminal_tool::TerminalAgentTool> =
        std::sync::OnceLock::new();
    TOOL.get_or_init(|| {
        crate::agents::terminal_tool::TerminalAgentTool::with_workspace(std::path::PathBuf::from(
            &rt.workspace_dir,
        ))
    })
}

/// Komutu çalıştırmadan ayrıştırır ve politikaya sorar.
pub fn terminal_check_command(command_line: String) -> Result<TerminalCheckResponse, String> {
    use crate::types::agent_tool::CallVerdict;

    let rt = require_runtime()?;
    let tool = user_terminal_tool(rt);
    let checked = crate::agents::user_terminal::check(tool, &command_line)?;

    let (verdict, reason) = match checked.verdict {
        CallVerdict::Allow => ("allow", String::new()),
        CallVerdict::Ask { reason } => ("ask", reason),
        CallVerdict::Deny { reason } => ("deny", reason),
    };
    Ok(TerminalCheckResponse {
        verdict: verdict.to_string(),
        reason,
        argv: checked.argv,
    })
}

/// Komutu çalıştırır. Deny → Err. Ask → `confirmed` true değilse Err.
pub async fn terminal_run_command(
    command_line: String,
    confirmed: bool,
) -> Result<TerminalRunResponse, String> {
    let rt = require_runtime()?;
    let tool = user_terminal_tool(rt);
    let res =
        crate::agents::user_terminal::run(tool, &rt.audit_log, &command_line, confirmed).await?;
    Ok(TerminalRunResponse {
        success: res.success,
        output: res.output,
        truncated: res.truncated,
    })
}

// ── Yüzey (surface) + masaüstü OpenShell ───────────────────
//
// Arayüz menüyü `terminal_surface()` ile kurar; deneme-yanılma ya da `help`
// metni ayrıştırma yok. Mobilde (CONSTRAINED) `allow_interactive == false`:
// yalnızca builtin listesi + git akışı. Masaüstünde OpenShell BİLİNÇLİDİR:
// açmak için `confirmed: true` şarttır ve Rust bunu kendi başına zorlar.

/// Terminalin o an ne yapabildiğinin bildirimsel özeti.
pub fn terminal_surface() -> Result<TerminalSurfaceResponse, String> {
    let rt = require_runtime()?;
    let surface = user_terminal_tool(rt).surface();
    Ok(TerminalSurfaceResponse {
        allow_interactive: surface.allow_interactive(),
        allow_execute: surface.allow_execute(),
        builtins: surface
            .builtins
            .iter()
            .map(|b| TerminalBuiltinInfoResponse {
                name: b.name.clone(),
                summary: b.summary.clone(),
            })
            .collect(),
    })
}

/// Masaüstü: interaktif shell oturumu açar. `confirmed` false ise REDDEDİLİR.
/// Dönen değer `session_id`'dir. Mobilde hata verir (sessizce yutmaz).
pub async fn terminal_shell_open(confirmed: bool) -> Result<u64, String> {
    let rt = require_runtime()?;
    let tool = user_terminal_tool(rt);
    if !tool.supports_interactive() {
        // Denetim izi + açık hata için user_terminal::shell_open'a bırak.
        return crate::agents::user_terminal::shell_open(tool, &rt.audit_log)
            .await
            .map(|id| id.as_u64());
    }
    if !confirmed {
        return Err("onay gerekli: interaktif shell açmak kullanıcı onayı ister".into());
    }
    crate::agents::user_terminal::shell_open(tool, &rt.audit_log)
        .await
        .map(|id| id.as_u64())
}

/// Açık shell oturumunda TEK satır çalıştırır (politika + meta reddi Rust'ta).
pub async fn terminal_shell_run(
    session_id: u64,
    command_line: String,
    confirmed: bool,
) -> Result<TerminalRunResponse, String> {
    let rt = require_runtime()?;
    let tool = user_terminal_tool(rt);
    let res = crate::agents::user_terminal::shell_run(
        tool,
        &rt.audit_log,
        mekanzeka_terminal::SessionId::from(session_id),
        &command_line,
        300,
        30_000,
        confirmed,
    )
    .await?;
    Ok(TerminalRunResponse {
        success: res.success,
        output: res.output,
        truncated: res.truncated,
    })
}

/// Shell oturumunu kapatır.
pub async fn terminal_shell_close(session_id: u64) -> Result<(), String> {
    let rt = require_runtime()?;
    crate::agents::user_terminal::shell_close(
        user_terminal_tool(rt),
        &rt.audit_log,
        mekanzeka_terminal::SessionId::from(session_id),
    )
    .await
}

/// Workspace araçlarını (oku/listele/ara/yaz/…) agent'ın araç listesine ekler.
/// Listede olmak izin vermez: her araç kendi `Workspace*` capability'sini
/// ister ve Governor/RiskEngine zincirinden geçer.
pub(crate) fn append_workspace_tools(
    rt: &crate::bridge::state::MobileRuntime,
    tools: &mut Vec<std::sync::Arc<dyn crate::types::agent_tool::AgentTool>>,
) {
    use crate::agents::workspace_tool::{WorkspaceAgentTool, WorkspaceToolKind};
    let Some(ws) = rt.workspace.as_ref() else {
        return;
    };
    for kind in WorkspaceToolKind::ALL {
        tools.push(std::sync::Arc::new(WorkspaceAgentTool::new(
            ws.clone(),
            kind,
        )));
    }
}

/// Terminal/git yetenekleri. Runtime başlatılmadan da çağrılabilir (salt okunur).
pub fn environment_capabilities() -> EnvironmentCapabilitiesResponse {
    use mekanzeka_terminal::{ExecutionBackend, ExecutionMode};

    let backend = crate::agents::terminal_tool::build_backend();
    let caps = backend.capabilities();
    let git = mekanzeka_workspace::default_backend();
    EnvironmentCapabilitiesResponse {
        terminal_mode: match backend.mode() {
            ExecutionMode::Process => "process",
            ExecutionMode::Embedded => "embedded",
        }
        .to_string(),
        spawns_process: caps.spawns_process,
        pty: caps.pty,
        builtin_commands: backend.builtin().names(),
        git_backend: git.name().to_string(),
        git_worktrees: git.capabilities().worktrees,
    }
}
