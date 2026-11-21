// ============================================================
// src/agents/terminal_tool.rs
//
// V10 Faz 1 + mekanzeka-terminal 0.8.4 uyumu:
// Create/Execute/Remove bir-shot akışı 0.8 ile aynı kalır.
// OpenShell / RunUntilIdle: desktop-only API (shell_open / shell_run / shell_close).
// AgentTool::invoke hâlâ one-shot Execute (shell meta yok).
//
// V10 Faz 1: mekanzeka-terminal crate'ini, mevcut guarded AgentTool
// hattına (Governor → Approval → Audit) bağlayan adaptör.
//
// TASARIM İLKESİ ("elmas"): terminal, sistemin şimdiye dek gördüğü en
// tehlikeli yetenek — bu yüzden ne capability ne risk kararı burada
// ATLANMIYOR. Adaptör sadece kendini dürüstçe tanıtır:
//   - required_capability() → TerminalExecution (grant edilmeden çalışmaz)
//   - risk_level()          → High (varsayılan politika Block; onay
//                             akışı için HighRiskPolicy::RequireApproval)
// Asıl kararı yine SecurityGovernor verir; bu dosya karar VERMEZ.
//
// ARGÜMAN SÖZLEŞMESİ (shell YOK): arguments[0] = program,
// arguments[1..] = o programın argümanları. Örn. ["git", "status"].
// Bir shell string'i ("ls && rm -rf /") ASLA yorumlanmaz — `&&`, `;`,
// `$()` gibi meta-karakterler düz argüman olarak programa iletilir.
// Bu, CommandSpec'in tasarımından gelen gerçek bir enjeksiyon savunması.
//
// BİLİNEN SINIRLAMALAR (dürüstçe):
//   1. (B9 ile KISMEN ÇÖZÜLDÜ) Workspace verilmişse komut orada koşar ve
//      yol argümanları workspace dışına çıkamaz (security::path_confinement;
//      `/etc/passwd`, `../x`, dışarı işaret eden symlink → Deny). Program
//      kendi başına dışarıyı açarsa (yapılandırma, ağ) engellenemez; tam
//      hapis için sistem düzeyi sandbox gerekir.
//   2. (B4 ile ÇÖZÜLDÜ) Karar artık argüman-bazlı: assess_call →
//      security::command_policy (Deny > Allow > Ask). `sh -c` reddedilir,
//      `git status` onaysız çalışır, `git commit` onay ister. Yol-bazlı
//      kurallar (gizli dosya okuma) hâlâ yok — workspace kök hapsi işi.
//   3. AgentTool::invoke → one-shot Execute (shell meta yok).
//      Desktop'ta ek API: shell_open / shell_run / shell_close (OpenShell).
//      Mobil (CONSTRAINED): OpenShell Unsupported; git Execute + builtins.
// ============================================================

use std::path::PathBuf;
use std::sync::Arc;

use async_trait::async_trait;
use mekanzeka_terminal::{
    AdaptiveBackend, AgentTerminalTool, CommandBuilder, Environment, ExecutionMode, SessionId,
    TerminalCapabilities, TerminalSessionManager, TerminalSurface, TerminalToolRequest,
    TerminalToolResponse,
};

use crate::agents::capabilities::AgentCapability;
use crate::agents::tools::git_builtin::GitBuiltin;
use crate::security::command_policy::CommandPolicy;
use crate::security::terminal_limits::{TerminalLimits, TerminalLimitsConfig};
use crate::types::agent_tool::{AgentTool, CallVerdict, RiskLevel};

/// Çocuk sürece geçirilmesine İZİN verilen ortam değişkenleri.
/// Geri kalan her şey (özellikle `*_API_KEY` gibi sırlar) temizlenir —
/// aksi halde agent `env` çalıştırıp sırları çıktıya, oradan da AI
/// provider'a geri gönderebilirdi.
const ENV_ALLOWLIST: &[&str] = &["PATH", "HOME", "LANG", "TMPDIR", "TERM"];

/// Platforma uygun yürütme arka ucu: masaüstü/Termux'ta gerçek süreç, iOS ve
/// Android mağaza sürümünde süreçsiz yerleşik komutlar (`git` dahil).
/// `MEKANZEKA_TERMINAL_MODE=process|embedded` ile zorlanabilir.
pub(crate) fn build_backend() -> AdaptiveBackend {
    build_backend_with_mode(detect_mode())
}

/// Üretimde ortam/platform kararı; testlerde ortam değişkeninden BAĞIMSIZ olarak
/// `Process` (gerçek programlara dayanan testler `MEKANZEKA_TERMINAL_MODE`
/// ayarından etkilenmesin). Yerleşik kip testleri kipi açıkça verir.
fn detect_mode() -> ExecutionMode {
    #[cfg(test)]
    {
        ExecutionMode::Process
    }
    #[cfg(not(test))]
    {
        ExecutionMode::detect()
    }
}

pub(crate) fn build_backend_with_mode(mode: ExecutionMode) -> AdaptiveBackend {
    let mut backend = AdaptiveBackend::new(mode);
    backend
        .builtin_mut()
        .register(Arc::new(GitBuiltin::platform()));
    backend
}

/// Kaynak-sınırı sınıfı (denetim izi için). TİPLİ: hata metni ayrıştırılmaz.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LimitClass {
    /// Süre aşımı (`Timeout`).
    Timeout,
    /// Çıktı sınırı (`OutputLimitExceeded`).
    Output,
    /// Oturum/PTY kabul sınırı (`LimitExceeded`).
    Admission,
}

impl LimitClass {
    /// Denetim kaydındaki kararlı ad.
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Timeout => "timeout",
            Self::Output => "output",
            Self::Admission => "admission",
        }
    }
}

/// `TerminalError` → sınır sınıfı. BİLEREK joker (`_`) YOK: crate'e yeni bir hata
/// varyantı eklenirse burası DERLENMEZ ve sınıflandırma kararı zorunlu olur.
pub(crate) fn limit_class(e: &mekanzeka_terminal::TerminalError) -> Option<LimitClass> {
    use mekanzeka_terminal::TerminalError as E;
    match e {
        E::Timeout(_) => Some(LimitClass::Timeout),
        E::OutputLimitExceeded(_) => Some(LimitClass::Output),
        E::LimitExceeded { .. } => Some(LimitClass::Admission),
        E::Spawn(_)
        | E::Io(_)
        | E::Cancelled
        | E::InvalidWorkingDirectory(_)
        | E::InvalidCommand(_)
        | E::Unsupported(_)
        | E::UnknownSession(_)
        | E::InvalidState { .. } => None,
    }
}

/// Hata + (varsa) tipli sınır sınıfı. Köprüye giden `String` API'leri `message`'ı verir.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TerminalFailure {
    pub limit: Option<LimitClass>,
    pub message: String,
}

impl TerminalFailure {
    fn new(limit: Option<LimitClass>, message: String) -> Self {
        Self { limit, message }
    }
}

pub struct TerminalAgentTool {
    inner: Arc<AgentTerminalTool<AdaptiveBackend>>,
    /// B4: argüman-bazlı karar (allow/ask/deny). Bkz. security::command_policy.
    policy: CommandPolicy,
    /// Komutların çalışma dizini + HOME'u. None → süreç cwd'si (eski
    /// davranış; Android'de "/" ve salt-okunur olduğundan işe yaramaz).
    workspace: Option<PathBuf>,
    /// Politika dosyasından (`MEKANZEKA_TERMINAL_LIMITS`) gelen kaynak limitleri.
    limits: TerminalLimits,
    /// Kalıcı shell oturumlarının DOĞRULANMIŞ şimdiki dizini (kanonik, kök içinde).
    /// `None` değer = dizin belirsiz (doğrulanamadı): yalnız `cd` kabul edilir.
    shell_cwds: std::sync::Mutex<std::collections::HashMap<String, Option<PathBuf>>>,
}

/// `assess_shell_line` sonucu: kabuğa GERÇEKTEN gönderilecek satır + (cd ise) hedef dizin.
#[derive(Debug)]
struct ShellPlan {
    line: String,
    new_cwd: Option<PathBuf>,
}

/// Yönetici + PTY limitleriyle oturum yöneticisi kurar.
fn build_inner(
    backend: AdaptiveBackend,
    limits: &TerminalLimits,
) -> Arc<AgentTerminalTool<AdaptiveBackend>> {
    Arc::new(AgentTerminalTool::new(
        TerminalSessionManager::with_configured_limits(
            backend,
            limits.manager.clone(),
            limits.pty.clone(),
        ),
    ))
}

impl TerminalAgentTool {
    pub fn new() -> Self {
        Self::with_policy(CommandPolicy::load())
    }

    /// Belirli bir politikayla (testler / özel kurulum).
    pub fn with_policy(policy: CommandPolicy) -> Self {
        Self::with_policy_and_limits(policy, TerminalLimitsConfig::load())
    }

    /// Belirli politika + belirli kaynak limitleriyle (testler / özel kurulum).
    pub fn with_policy_and_limits(policy: CommandPolicy, limits: TerminalLimits) -> Self {
        Self {
            inner: build_inner(build_backend(), &limits),
            policy,
            workspace: None,
            limits,
            shell_cwds: Default::default(),
        }
    }

    /// Belirli bir yürütme kipiyle (testler / mağaza simülasyonu).
    pub fn with_workspace_and_mode(dir: PathBuf, mode: ExecutionMode) -> Self {
        let _ = std::fs::create_dir_all(&dir);
        let mut tool = Self::new();
        tool.inner = build_inner(build_backend_with_mode(mode), &tool.limits);
        tool.workspace = Some(dir);
        tool
    }

    /// Varsayılan politika + belirli bir çalışma alanı (uygulamada kullanılan).
    /// Dizin yoksa oluşturulur.
    pub fn with_workspace(dir: PathBuf) -> Self {
        let _ = std::fs::create_dir_all(&dir);
        let mut tool = Self::new();
        tool.workspace = Some(dir);
        tool
    }

    /// Etkin yürütme arka ucunun yetenekleri (süreç / PTY var mı?).
    pub fn capabilities(&self) -> TerminalCapabilities {
        self.inner.manager().capabilities()
    }

    /// Kurumsal keşif yüzeyi: capabilities + kayıtlı builtin kataloğu.
    /// UI / agent `help` parse etmez; bu snapshot ile aksiyon seçer.
    pub fn surface(&self) -> TerminalSurface {
        self.inner.surface()
    }

    /// Interactive shell (OpenShell) yalnızca desktop/FULL için.
    pub fn supports_interactive(&self) -> bool {
        self.surface().allow_interactive()
    }

    /// Agent-facing OpenShell subset: reject shell grammar before forwarding
    /// the original line to the interactive shell, then apply CommandPolicy.
    /// This remains weaker than structured Execute and must not be treated as
    /// an OS sandbox.
    fn assess_shell_line(
        &self,
        session_id: Option<SessionId>,
        command_line: &str,
        confirmed: bool,
    ) -> Result<ShellPlan, String> {
        // This endpoint forwards the original string to an interactive shell.
        // A whitespace split is NOT a shell parser: newlines, quoting, escapes,
        // expansions and globbing can change the command actually executed.
        // Keep the agent-facing subset deliberately small and reject shell syntax
        // rather than attempting to parse it with string matching.
        if command_line.chars().any(|c| c.is_control()) {
            return Err(
                "shell: kontrol karakterleri (satır sonu dahil) yasak — Execute kullan".into(),
            );
        }
        let line = command_line.trim();
        if line.is_empty() {
            return Err("shell: boş komut satırı".into());
        }
        const META: &[char] = &[
            '&', '|', ';', '`', '$', '>', '<', '(', ')', '{', '}', '[', ']', '*', '?', '~', '!',
            '#', '\\', '\'', '"',
        ];
        if let Some(ch) = line.chars().find(|ch| META.contains(ch)) {
            return Err(format!(
                "shell: kabuk sözdizimi `{ch}` agent OpenShell yolunda yasak — güvenli Execute kullan"
            ));
        }
        let argv: Vec<String> = line.split_whitespace().map(|s| s.to_string()).collect();
        if argv.is_empty() {
            return Err("shell: boş komut satırı".into());
        }
        let mut plan = ShellPlan {
            line: line.to_string(),
            new_cwd: None,
        };
        if let Some(ws) = &self.workspace {
            // Göreli yollar oturumun GERÇEK şimdiki dizinine göre çözülür; `cd` hedefi
            // kendimiz çözülür ve kabuğa MUTLAK yol olarak gönderilir (CDPATH/HOME/`-`
            // gibi ortam bağımlılıkları devre dışı).
            let known = self.tracked_cwd(session_id);
            let root = std::fs::canonicalize(ws).unwrap_or_else(|_| ws.clone());
            if argv[0] == "cd" {
                if argv.len() > 2 {
                    return Err("reddedildi: cd tek bir dizin argümanı alır".into());
                }
                let arg = argv.get(1).map(String::as_str).unwrap_or("");
                if arg.starts_with('-') {
                    return Err("reddedildi: cd seçenekleri ve `cd -` desteklenmez".into());
                }
                let base = known.flatten().unwrap_or_else(|| root.clone());
                let target = crate::security::path_confinement::resolve_dir(ws, &base, arg)
                    .map_err(|e| format!("reddedildi: {e}"))?;
                let shown = target.display().to_string();
                if shown
                    .chars()
                    .any(|c| c.is_whitespace() || c.is_control() || META.contains(&c))
                {
                    return Err("reddedildi: dizin yolu özel karakter içeriyor".into());
                }
                plan.line = format!("cd {shown}");
                plan.new_cwd = Some(target);
            } else {
                let cwd = match known {
                    None => root,
                    Some(Some(p)) => p,
                    Some(None) => {
                        return Err(
                            "reddedildi: oturum dizini doğrulanamadı — önce `cd` ile dizini yeniden ayarla"
                                .into(),
                        );
                    }
                };
                if let Err(reason) =
                    crate::security::path_confinement::check_arguments_in(ws, &cwd, &argv)
                {
                    return Err(format!("reddedildi: {reason}"));
                }
            }
        }
        match self.policy.assess(&argv) {
            CallVerdict::Deny { reason } => Err(format!("reddedildi: {reason}")),
            CallVerdict::Ask { reason } if !confirmed => Err(format!("onay gerekli: {reason}")),
            _ => Ok(plan),
        }
    }

    /// Oturumun izlenen dizini: `None` = izlenmiyor (kök), `Some(None)` = belirsiz.
    fn tracked_cwd(&self, id: Option<SessionId>) -> Option<Option<PathBuf>> {
        let id = id?;
        let map = self.shell_cwds.lock().unwrap_or_else(|e| e.into_inner());
        map.get(&id.to_string()).cloned()
    }

    fn set_tracked_cwd(&self, id: SessionId, cwd: Option<PathBuf>) {
        self.shell_cwds
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .insert(id.to_string(), cwd);
    }

    /// `cd` sonrası kabuğun GERÇEK dizinini `pwd -P` ile doğrular.
    async fn verify_cwd(&self, session_id: SessionId, expected: &std::path::Path) -> bool {
        let r = self
            .inner
            .call(TerminalToolRequest::RunUntilIdle {
                session_id,
                command_line: "pwd -P".into(),
                idle_ms: 200,
                timeout_ms: 3_000,
            })
            .await;
        match r {
            Ok(TerminalToolResponse::RunOutput(res)) => {
                let want = expected.display().to_string();
                res.output_string().lines().any(|l| l.trim() == want)
            }
            _ => false,
        }
    }

    /// Desktop: PersistentShell oturumu açar. Mobilde hata döner.
    ///
    /// Akış: Create → OpenShell → WaitUntilIdle (prompt drain).
    /// Kapatmak için [`shell_close`].
    pub async fn shell_open(&self) -> Result<SessionId, String> {
        self.shell_open_typed().await.map_err(|f| f.message)
    }

    /// [`shell_open`] + tipli sınır sınıfı (denetim izi için).
    pub async fn shell_open_typed(&self) -> Result<SessionId, TerminalFailure> {
        let mut limit = None;
        self.shell_open_inner(&mut limit)
            .await
            .map_err(|m| TerminalFailure::new(limit, m))
    }

    async fn shell_open_inner(&self, limit: &mut Option<LimitClass>) -> Result<SessionId, String> {
        if !self.supports_interactive() {
            return Err(
                "OpenShell bu ortamda yok (constrained/mobile) — git için Execute kullan".into(),
            );
        }
        let session = match self
            .inner
            .call(TerminalToolRequest::Create {
                cwd: self.workspace.clone(),
            })
            .await
            .map_err(|e| {
                *limit = limit_class(&e);
                e.to_string()
            })? {
            TerminalToolResponse::SessionCreated(s) => s,
            _ => return Err("terminal: beklenmeyen yanıt (shell oturum oluşturma)".into()),
        };
        match self
            .inner
            .call(TerminalToolRequest::OpenShell {
                session_id: session.id,
                shell: None,
            })
            .await
        {
            Ok(TerminalToolResponse::ShellOpened) => {}
            Ok(_) => {
                let _ = self
                    .inner
                    .call(TerminalToolRequest::Remove {
                        session_id: session.id,
                    })
                    .await;
                return Err("terminal: beklenmeyen yanıt (OpenShell)".into());
            }
            Err(e) => {
                let _ = self
                    .inner
                    .call(TerminalToolRequest::Remove {
                        session_id: session.id,
                    })
                    .await;
                *limit = limit_class(&e);
                return Err(e.to_string());
            }
        }
        // Prompt / banner drain
        let _ = self
            .inner
            .call(TerminalToolRequest::WaitUntilIdle {
                session_id: session.id,
                idle_ms: 300,
                timeout_ms: 5_000,
            })
            .await;
        if let Some(ws) = &self.workspace {
            let root = std::fs::canonicalize(ws).unwrap_or_else(|_| ws.clone());
            self.set_tracked_cwd(session.id, Some(root));
        }
        Ok(session.id)
    }

    /// Desktop shell oturumunda bir satır çalıştırır (idle/timeout).
    ///
    /// `confirmed`: Ask politikası için kullanıcı onayı. Meta (`&&`, `|`, …)
    /// agent yolunda her zaman reddedilir — Execute kadar güvenli değildir.
    pub async fn shell_run(
        &self,
        session_id: SessionId,
        command_line: &str,
        idle_ms: u64,
        timeout_ms: u64,
        confirmed: bool,
    ) -> Result<String, String> {
        self.shell_run_typed(session_id, command_line, idle_ms, timeout_ms, confirmed)
            .await
            .map_err(|f| f.message)
    }

    /// [`shell_run`] + tipli sınır sınıfı (denetim izi için).
    pub async fn shell_run_typed(
        &self,
        session_id: SessionId,
        command_line: &str,
        idle_ms: u64,
        timeout_ms: u64,
        confirmed: bool,
    ) -> Result<String, TerminalFailure> {
        let mut limit = None;
        self.shell_run_inner(
            session_id,
            command_line,
            idle_ms,
            timeout_ms,
            confirmed,
            &mut limit,
        )
        .await
        .map_err(|m| TerminalFailure::new(limit, m))
    }

    async fn shell_run_inner(
        &self,
        session_id: SessionId,
        command_line: &str,
        idle_ms: u64,
        timeout_ms: u64,
        confirmed: bool,
        limit: &mut Option<LimitClass>,
    ) -> Result<String, String> {
        if !self.supports_interactive() {
            return Err(
                "OpenShell bu ortamda yok (constrained/mobile) — git için Execute kullan".into(),
            );
        }
        let plan = self.assess_shell_line(Some(session_id), command_line, confirmed)?;
        let response = self
            .inner
            .call(TerminalToolRequest::RunUntilIdle {
                session_id,
                command_line: plan.line.clone(),
                idle_ms,
                timeout_ms,
            })
            .await
            .map_err(|e| {
                *limit = limit_class(&e);
                e.to_string()
            });
        // `cd` sonrası dizin izlemesi: kabuğun gerçek dizini doğrulanamazsa
        // BELİRSİZ işaretlenir (sonraki komutlar yalnız yeni bir `cd` ile açılır).
        if let Some(target) = &plan.new_cwd {
            let ok = response.is_ok() && self.verify_cwd(session_id, target).await;
            self.set_tracked_cwd(session_id, ok.then(|| target.clone()));
        }
        match response? {
            TerminalToolResponse::RunOutput(result) => {
                let mut text = result.output_string();
                if result.timed_out {
                    text.push_str(
                        "
[timed_out]",
                    );
                }
                if result.exited {
                    text.push_str(
                        "
[shell_exited]",
                    );
                }
                Ok(text)
            }
            _ => Err("terminal: beklenmeyen yanıt (RunUntilIdle)".into()),
        }
    }

    /// Shell oturumunu kapatır (Kill + Remove).
    pub async fn shell_close(&self, session_id: SessionId) -> Result<(), String> {
        self.shell_cwds
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .remove(&session_id.to_string());
        let _ = self
            .inner
            .call(TerminalToolRequest::Kill { session_id })
            .await;
        let _ = self
            .inner
            .call(TerminalToolRequest::Remove { session_id })
            .await;
        Ok(())
    }

    /// Desktop tek-seferlik shell komutu: open → run → close.
    pub async fn shell_run_once(
        &self,
        command_line: &str,
        idle_ms: u64,
        timeout_ms: u64,
        confirmed: bool,
    ) -> Result<String, String> {
        // Politika open'dan önce: gereksiz PTY açılmasın.
        if !self.supports_interactive() {
            return Err(
                "OpenShell bu ortamda yok (constrained/mobile) — git için Execute kullan".into(),
            );
        }
        self.assess_shell_line(None, command_line, confirmed)?;
        let id = self.shell_open().await?;
        let out = self
            .shell_run(id, command_line, idle_ms, timeout_ms, confirmed)
            .await;
        let _ = self.shell_close(id).await;
        out
    }

    /// B9: yol argümanları workspace dışına çıkıyorsa gerekçe.
    fn confinement_error(&self, arguments: &[String]) -> Option<String> {
        let ws = self.workspace.as_ref()?;
        crate::security::path_confinement::check_arguments(ws, arguments).err()
    }

    /// Ortamı temizleyip sadece allowlist'teki değişkenleri geçirir.
    fn sanitized_environment(&self) -> Environment {
        let mut env = Environment::new().clear();
        for key in ENV_ALLOWLIST {
            if let Ok(value) = std::env::var(key) {
                env = env.set(*key, value);
            }
        }
        // Çalışma alanı varsa HOME oraya işaret eder (`~`, git config vb.
        // uygulama sandbox'ında yazılabilir bir yere düşsün).
        if let Some(ws) = &self.workspace {
            env = env.set("HOME", ws.display().to_string());
        }
        env
    }
}

impl Default for TerminalAgentTool {
    fn default() -> Self {
        Self::new()
    }
}

#[async_trait]
impl AgentTool for TerminalAgentTool {
    fn name(&self) -> &'static str {
        "terminal"
    }

    fn description(&self) -> &'static str {
        "Runs ONE program (no shell). arguments[0] is ONLY the program name (no spaces), \
         every other word is a SEPARATE array element: [\"touch\", \"deneme.txt\"], \
         [\"git\", \"status\"]. Never put a whole command line in one string. \
         Shell syntax like && ; | is NOT interpreted. Runs in the app workspace directory; file paths must stay inside it \
         (no absolute paths outside, no ..)."
    }

    fn required_capability(&self) -> Option<AgentCapability> {
        Some(AgentCapability::TerminalExecution)
    }

    fn risk_level(&self) -> RiskLevel {
        RiskLevel::High
    }

    /// B4: tool-bazlı sabit High yerine komutun KENDİSİNE göre karar:
    /// `sh -c` → Deny, `git status` → Allow, `git commit` → Ask.
    ///
    /// B9: workspace verilmişse yol argümanları kökün dışına çıkamaz;
    /// çıkıyorsa Deny (onayla bile çalışmaz).
    fn assess_call(&self, arguments: &[String]) -> Option<CallVerdict> {
        let verdict = self.policy.assess(arguments);
        if matches!(verdict, CallVerdict::Deny { .. }) {
            return Some(verdict);
        }
        if let Some(reason) = self.confinement_error(arguments) {
            return Some(CallVerdict::Deny { reason });
        }
        Some(verdict)
    }

    async fn invoke(&self, arguments: Vec<String>) -> Result<String, String> {
        self.invoke_typed(arguments).await.map_err(|f| f.message)
    }
}

impl TerminalAgentTool {
    /// `AgentTool::invoke` + tipli sınır sınıfı (denetim izi için).
    pub async fn invoke_typed(&self, arguments: Vec<String>) -> Result<String, TerminalFailure> {
        let mut limit = None;
        self.invoke_inner(arguments, &mut limit)
            .await
            .map_err(|m| TerminalFailure::new(limit, m))
    }

    async fn invoke_inner(
        &self,
        arguments: Vec<String>,
        limit: &mut Option<LimitClass>,
    ) -> Result<String, String> {
        // TOCTOU pencere A: onay beklerken FS değişmiş olabilir → yeniden denetle.
        if let Some(reason) = self.confinement_error(&arguments) {
            return Err(format!("reddedildi: {reason}"));
        }
        let mut iter = arguments.iter().cloned();
        let program = iter
            .next()
            .ok_or_else(|| "terminal: program belirtilmedi (arguments[0] boş)".to_string())?;
        let args: Vec<String> = iter.collect();
        let program_name = program.clone();

        let command = CommandBuilder::new(program)
            .map_err(|e| {
                *limit = limit_class(&e);
                e.to_string()
            })?
            .args(args)
            .env(self.sanitized_environment())
            .limits(self.limits.exec.clone())
            .build();

        let session = match self
            .inner
            .call(TerminalToolRequest::Create {
                cwd: self.workspace.clone(),
            })
            .await
            .map_err(|e| {
                *limit = limit_class(&e);
                e.to_string()
            })? {
            TerminalToolResponse::SessionCreated(s) => s,
            _ => return Err("terminal: beklenmeyen yanıt (oturum oluşturma)".to_string()),
        };

        // TOCTOU pencere B: session create ile Execute arası symlink yarışı.
        // Tam kapanış için O_NOFOLLOW/openat gerekir; burada pencere daraltılır.
        if let Some(reason) = self.confinement_error(&arguments) {
            let _ = self
                .inner
                .call(TerminalToolRequest::Remove {
                    session_id: session.id,
                })
                .await;
            return Err(format!("reddedildi (execute öncesi re-check): {reason}"));
        }

        let result = self
            .inner
            .call(TerminalToolRequest::Execute {
                session_id: session.id,
                command,
            })
            .await;

        // Sonuç ne olursa olsun oturum temizlensin (sızıntı olmasın).
        let _ = self
            .inner
            .call(TerminalToolRequest::Remove {
                session_id: session.id,
            })
            .await;

        match result {
            Ok(TerminalToolResponse::Executed(process)) => {
                if process.status.success() {
                    Ok(process.output.stdout_string())
                } else {
                    let code = process
                        .status
                        .code()
                        .map(|c| c.to_string())
                        .unwrap_or_else(|| "sinyal".to_string());
                    Err(format!(
                        "komut {code} koduyla başarısız oldu: {}",
                        process.output.stderr_string()
                    ))
                }
            }
            Ok(_) => Err("terminal: beklenmeyen yanıt (çalıştırma)".to_string()),
            Err(e) => {
                *limit = limit_class(&e);
                Err(explain_spawn_failure(&program_name, e.to_string()))
            }
        }
    }
}

/// Süreç hiç başlatılamadıysa (program yok / yürütme izni yok) ham işletim
/// sistemi hatası ("Permission denied (os error 13)") kullanıcıyı yanıltır:
/// asıl sebep çoğu zaman yanlış/olmayan bir program adıdır (ör. doğal dil
/// cümlesi yazmak). Net bir açıklama ekler; diğer hatalara dokunmaz.
pub(crate) fn explain_spawn_failure(program: &str, raw: String) -> String {
    let lower = raw.to_lowercase();
    let spawn_failed = lower.contains("failed to spawn");
    let missing_or_denied = lower.contains("permission denied")
        || lower.contains("no such file")
        || lower.contains("not found");
    if spawn_failed && missing_or_denied {
        format!(
            "'{program}' programı başlatılamadı (bulunamadı ya da çalıştırma izni yok). \
             Bu bir komut satırıdır, doğal dil değil: gerçek bir program adıyla başla, \
             örn. ls, touch notlar.txt, echo merhaba. Ayrıntı: {raw}"
        )
    } else {
        raw
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn declares_high_risk_and_terminal_capability() {
        let tool = TerminalAgentTool::new();
        assert_eq!(tool.name(), "terminal");
        assert_eq!(tool.risk_level(), RiskLevel::High);
        assert_eq!(
            tool.required_capability(),
            Some(AgentCapability::TerminalExecution)
        );
        assert!(!tool.description().is_empty());
    }

    #[test]
    fn assess_call_uses_the_argument_policy() {
        let tool = TerminalAgentTool::with_policy(CommandPolicy::default_policy());
        let a = |x: &[&str]| x.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        assert!(matches!(
            tool.assess_call(&a(&["sh", "-c", "id"])),
            Some(CallVerdict::Deny { .. })
        ));
        assert_eq!(
            tool.assess_call(&a(&["git", "status"])),
            Some(CallVerdict::Allow)
        );
        assert!(matches!(
            tool.assess_call(&a(&["git", "commit"])),
            Some(CallVerdict::Ask { .. })
        ));
        assert!(matches!(
            tool.assess_call(&[]),
            Some(CallVerdict::Deny { .. })
        ));
    }

    #[tokio::test]
    async fn empty_arguments_are_rejected() {
        let tool = TerminalAgentTool::new();
        let result = tool.invoke(vec![]).await;
        assert!(result.is_err());
    }

    /// Politika dosyasından gelen limit gerçekten Execute'a uygulanır.
    #[cfg(unix)]
    #[tokio::test]
    async fn configured_exec_timeout_is_enforced() {
        let limits = TerminalLimitsConfig::from_json_str(r#"{"exec_timeout_secs":1}"#)
            .and_then(TerminalLimitsConfig::into_limits)
            .expect("geçerli limit");
        let tool =
            TerminalAgentTool::with_policy_and_limits(CommandPolicy::default_policy(), limits);
        let started = std::time::Instant::now();
        let err = tool
            .invoke(vec!["sleep".to_string(), "10".to_string()])
            .await
            .expect_err("1 sn limit aşılmalı");
        assert!(err.contains("timed out"), "zaman aşımı bekleniyordu: {err}");
        assert!(
            started.elapsed() < std::time::Duration::from_secs(8),
            "limit zamanında kesmedi"
        );
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn runs_a_program_and_returns_stdout() {
        let tool = TerminalAgentTool::new();
        let out = tool
            .invoke(vec!["echo".to_string(), "merhaba".to_string()])
            .await
            .expect("echo çalışmalı");
        assert_eq!(out.trim(), "merhaba");
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn failing_command_reports_exit_code() {
        let tool = TerminalAgentTool::new();
        let err = tool
            .invoke(vec!["false".to_string()])
            .await
            .expect_err("`false` başarısız olmalı");
        assert!(err.contains("koduyla başarısız"), "hata: {err}");
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn shell_metacharacters_are_not_interpreted() {
        // `echo a && echo b` bir shell'e verilseydi iki satır basardı.
        // Shell yok: "&&" düz bir argüman olarak echo'ya gider.
        let tool = TerminalAgentTool::new();
        let out = tool
            .invoke(vec![
                "echo".to_string(),
                "a".to_string(),
                "&&".to_string(),
                "echo".to_string(),
                "b".to_string(),
            ])
            .await
            .unwrap();
        assert_eq!(out.trim(), "a && echo b");
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn commands_run_inside_the_workspace_with_home_pointing_there() {
        let ws = std::env::temp_dir().join(format!("mekanzeka_ws_{}", uuid::Uuid::new_v4()));
        let tool = TerminalAgentTool::with_workspace(ws.clone());
        assert!(ws.is_dir(), "workspace oluşturulmalı");

        // cwd = workspace
        let out = tool.invoke(vec!["pwd".to_string()]).await.unwrap();
        assert_eq!(
            std::fs::canonicalize(out.trim()).unwrap(),
            std::fs::canonicalize(&ws).unwrap()
        );

        // yazılabilir: touch workspace'te dosya oluşturur
        tool.invoke(vec!["touch".to_string(), "deneme.txt".to_string()])
            .await
            .expect("touch workspace'te çalışmalı");
        assert!(ws.join("deneme.txt").is_file());

        // HOME workspace'e işaret eder
        let env_out = tool.invoke(vec!["env".to_string()]).await.unwrap();
        assert!(
            env_out
                .lines()
                .any(|l| l == format!("HOME={}", ws.display())),
            "HOME workspace olmalı: {env_out}"
        );
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn secrets_in_environment_are_not_leaked_to_child() {
        // SAFETY: test sürecinde tek başına ayarlanan, benzersiz isimli değişken.
        unsafe {
            std::env::set_var("MEKANZEKA_TEST_SECRET_API_KEY", "super-secret-value");
        }

        let tool = TerminalAgentTool::new();
        // `env` çıktısında sır GÖRÜNMEMELİ (allowlist dışı → temizlendi).
        let out = tool.invoke(vec!["env".to_string()]).await.unwrap();

        assert!(
            !out.contains("super-secret-value"),
            "ortam sırrı çocuk sürece sızdı: {out}"
        );
        assert!(!out.contains("MEKANZEKA_TEST_SECRET_API_KEY"));
    }

    #[cfg(unix)]
    #[tokio::test]
    async fn paths_outside_the_workspace_are_denied_and_never_run() {
        let ws = std::env::temp_dir().join(format!("mekanzeka_ws_{}", uuid::Uuid::new_v4()));
        let tool = TerminalAgentTool::with_workspace(ws.clone());
        let a = |x: &[&str]| x.iter().map(|s| s.to_string()).collect::<Vec<_>>();

        // politika onsuz Ask/Allow derdi; yol hapsi Deny'a çevirir
        for cmd in [
            a(&["cat", "/etc/passwd"]),
            a(&["ls", ".."]),
            a(&["touch", "../kacti.txt"]),
            a(&["ls", "/"]),
        ] {
            assert!(
                matches!(tool.assess_call(&cmd), Some(CallVerdict::Deny { .. })),
                "{cmd:?} Deny olmalı"
            );
            // onay atlansa bile invoke kendi başına reddeder
            let err = tool.invoke(cmd.clone()).await.expect_err("çalışmamalı");
            assert!(err.contains("reddedildi"), "{err}");
        }
        assert!(!ws.parent().unwrap().join("kacti.txt").exists());

        // içerideki yol hâlâ çalışır
        assert_eq!(tool.assess_call(&a(&["ls", "."])), Some(CallVerdict::Allow));
        tool.invoke(a(&["touch", "alt.txt"])).await.unwrap();
        assert!(ws.join("alt.txt").is_file());
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[test]
    fn without_a_workspace_no_confinement_is_applied() {
        // Çalışma alanı verilmemiş (eski/test davranışı): yol denetimi yok.
        let tool = TerminalAgentTool::with_policy(CommandPolicy::default_policy());
        let a = |x: &[&str]| x.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        assert!(matches!(
            tool.assess_call(&a(&["cat", "/etc/hostname"])),
            Some(CallVerdict::Ask { .. })
        ));
    }

    fn temp_ws(tag: &str) -> PathBuf {
        let d = std::env::temp_dir().join(format!(
            "aeth-term-{tag}-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        std::fs::create_dir_all(&d).unwrap();
        d
    }

    #[tokio::test]
    async fn embedded_mode_runs_builtins_and_never_spawns_real_programs() {
        let ws = temp_ws("emb");
        let tool = TerminalAgentTool::with_workspace_and_mode(ws.clone(), ExecutionMode::Embedded);
        assert!(!tool.capabilities().spawns_process);
        assert!(!tool.capabilities().pty);
        let surface = tool.surface();
        assert!(surface.capabilities.is_constrained());
        assert!(surface.allow_execute());
        assert!(!surface.allow_interactive());
        assert!(!tool.supports_interactive());
        // Host registers GitBuiltin at backend build time.
        assert!(
            surface.has_builtin("git") || surface.has_builtin("help"),
            "expected git or help in catalog: {:?}",
            surface.builtin_names()
        );

        let a = |x: &[&str]| x.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        let help = tool.invoke(a(&["help"])).await.unwrap();
        assert!(help.contains("git"), "{help}");

        // `touch` gerçek bir program olsa da yerleşik değildir → çalışmaz, dosya oluşmaz.
        let err = tool.invoke(a(&["touch", "x.txt"])).await.unwrap_err();
        assert!(err.contains("127"), "{err}");
        assert!(!ws.join("x.txt").exists());

        // `git` yerleşik komutu: depo yok → 128 (fatal).
        let err = tool.invoke(a(&["git", "status"])).await.unwrap_err();
        // (`git` programı hiç yoksa CLI arka ucu "hata:" döner; ikisi de süreçsiz yol.)
        assert!(err.contains("128") || err.contains("hata"), "{err}");
        let _ = std::fs::remove_dir_all(&ws);
    }
    #[tokio::test]
    async fn shell_open_rejected_on_embedded() {
        let ws = temp_ws("shell-emb");
        let tool = TerminalAgentTool::with_workspace_and_mode(ws.clone(), ExecutionMode::Embedded);
        let err = tool
            .shell_open()
            .await
            .expect_err("mobile OpenShell kapalı olmalı");
        assert!(
            err.contains("OpenShell") || err.contains("constrained") || err.contains("mobile"),
            "{err}"
        );
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[tokio::test]
    async fn shell_run_once_echo_on_process_mode() {
        let ws = temp_ws("shell-proc");
        let tool = TerminalAgentTool::with_workspace_and_mode(ws.clone(), ExecutionMode::Process);
        if !tool.supports_interactive() {
            let _ = std::fs::remove_dir_all(&ws);
            return; // CI without PTY
        }
        let out = tool
            .shell_run_once("printf shell-ok", 400, 8_000, true)
            .await
            .expect("shell_run_once");
        assert!(out.contains("shell-ok"), "{out}");
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[test]
    fn shell_line_rejects_newlines_expansion_quotes_and_escapes() {
        let tool = TerminalAgentTool::with_policy(CommandPolicy::default_policy());
        for line in [
            "echo safe\nid",
            "echo $HOME",
            "echo $(id)",
            "echo \"hello\"",
            "echo\\\n id",
            "echo *.txt",
        ] {
            assert!(
                tool.assess_shell_line(None, line, true).is_err(),
                "must reject: {line:?}"
            );
        }
        assert!(
            tool.assess_shell_line(None, "echo hello world", true)
                .is_ok()
        );
    }

    #[tokio::test]
    async fn shell_run_rejects_meta_and_honors_policy() {
        let ws = temp_ws("shell-meta");
        let tool = TerminalAgentTool::with_workspace_and_mode(ws.clone(), ExecutionMode::Process);
        let err = tool
            .shell_run_once("echo a && echo b", 400, 3_000, true)
            .await
            .expect_err("meta yasak");
        assert!(
            err.contains("kabuk sözdizimi") || err.contains("&"),
            "{err}"
        );

        let err = tool
            .shell_run_once("sh -c id", 400, 3_000, true)
            .await
            .expect_err("sh -c deny");
        assert!(
            err.starts_with("reddedildi:"),
            "politika reddi bekleniyordu: {err}"
        );
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[test]
    fn cd_is_resolved_by_the_host_and_sent_as_absolute_path() {
        let ws = temp_ws("cd-plan");
        std::fs::create_dir_all(ws.join("alt")).unwrap();
        std::fs::write(ws.join("dosya.txt"), "x").unwrap();
        let tool = TerminalAgentTool::with_workspace_and_mode(ws.clone(), ExecutionMode::Process);
        let root = std::fs::canonicalize(&ws).unwrap();

        let plan = tool.assess_shell_line(None, "cd alt", true).unwrap();
        assert_eq!(plan.new_cwd.as_deref(), Some(root.join("alt").as_path()));
        assert_eq!(plan.line, format!("cd {}", root.join("alt").display()));
        // Argümansız cd → HOME/CDPATH'e bırakılmaz, kök mutlak yolla gider.
        let plan = tool.assess_shell_line(None, "cd", true).unwrap();
        assert_eq!(plan.line, format!("cd {}", root.display()));

        for bad in [
            "cd ..",        // kökün üstü
            "cd -",         // OLDPWD'ye bağımlı
            "cd -P alt",    // seçenek
            "cd alt alt",   // birden çok argüman
            "cd dosya.txt", // dizin değil
            "cd yok",       // yok
            "cd /etc",      // kök dışı
            "pushd alt",    // dizin yığını
            "popd",
            "builtin cd ..",
            "command cd ..",
        ] {
            assert!(
                tool.assess_shell_line(None, bad, true).is_err(),
                "{bad} reddedilmeliydi"
            );
        }
        let _ = std::fs::remove_dir_all(&ws);
    }

    #[cfg(unix)]
    #[test]
    fn cd_into_symlink_that_points_outside_is_refused() {
        let ws = temp_ws("cd-sym");
        let outside = temp_ws("cd-sym-out");
        std::os::unix::fs::symlink(&outside, ws.join("kacis")).unwrap();
        let tool = TerminalAgentTool::with_workspace_and_mode(ws.clone(), ExecutionMode::Process);
        assert!(tool.assess_shell_line(None, "cd kacis", true).is_err());
        let _ = std::fs::remove_dir_all(&ws);
        let _ = std::fs::remove_dir_all(&outside);
    }

    /// Gerçek PTY: `cd alt` sonrası göreli yollar `alt/` içinden çözülür; orada duran
    /// ve dışarı işaret eden symlink, kökten bakınca görünmez olurdu.
    #[cfg(unix)]
    #[tokio::test]
    async fn persistent_shell_tracks_cwd_and_confines_relative_paths_against_it() {
        let ws = temp_ws("shell-cwd");
        let outside = temp_ws("shell-cwd-out");
        std::fs::create_dir_all(ws.join("alt")).unwrap();
        std::os::unix::fs::symlink(&outside, ws.join("alt").join("kacis")).unwrap();
        let tool = TerminalAgentTool::with_workspace_and_mode(ws.clone(), ExecutionMode::Process);
        let alt = std::fs::canonicalize(ws.join("alt")).unwrap();
        let id = tool.shell_open().await.expect("open");

        tool.shell_run(id, "cd alt", 300, 5_000, true)
            .await
            .expect("cd alt");
        let out = tool
            .shell_run(id, "pwd", 400, 5_000, true)
            .await
            .expect("pwd");
        assert!(out.contains(&alt.display().to_string()), "{out}");

        // Oturum alt/ içinde: `kacis` (dışarı symlink) artık görünür ve reddedilir.
        let err = tool
            .shell_run(id, "cat kacis/x", 300, 5_000, true)
            .await
            .unwrap_err();
        assert!(err.starts_with("reddedildi:"), "{err}");
        // `..` ile kökün üstüne çıkış hâlâ yasak; kökün içine dönüş serbest.
        assert!(
            tool.shell_run(id, "cd ../..", 300, 5_000, true)
                .await
                .is_err()
        );
        tool.shell_run(id, "cd ..", 300, 5_000, true)
            .await
            .expect("cd .. kökte kalır");
        let out = tool
            .shell_run(id, "pwd", 400, 5_000, true)
            .await
            .expect("pwd");
        let root = std::fs::canonicalize(&ws).unwrap();
        assert!(out.contains(&root.display().to_string()), "{out}");

        tool.shell_close(id).await.unwrap();
        let _ = std::fs::remove_dir_all(&ws);
        let _ = std::fs::remove_dir_all(&outside);
    }
}
