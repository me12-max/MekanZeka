import '../commands/command.dart';
import '../core/agent_capabilities.dart';
import '../l10n/app_localizations.dart';
import '../navigation/navigation_item.dart';
import '../state/panel_state.dart';

// Gösterim anı yerelleştirmesi: komut kaydı, etkinlik çubuğu, panel türleri ve
// yetki kataloğu bağlamsız katmanlarda tanımlıdır; veri olduğu gibi kalır,
// ekranda gösterilirken burada `l10n` ile çözülür. Varsayılan (yerleşik)
// metni değişmiş ya da bilinmeyen öğeler olduğu gibi gösterilir.

/// Yerleşik komutun gösterim kopyası (kimlik, işleyici ve `when` aynıdır).
Command localizeCommand(Command c, AppLocalizations l10n) {
  final title = _commandTitle(c, l10n);
  final description = c.description == null ? null : (_commandDescription(c, l10n) ?? c.description);
  return Command(
    id: c.id,
    title: title ?? c.title,
    category: _commandCategory(c.category, l10n),
    description: description,
    handler: c.handler,
    when: c.when,
  );
}

List<Command> localizeCommands(Iterable<Command> all, AppLocalizations l10n) =>
    [for (final c in all) localizeCommand(c, l10n)];

String? _commandTitle(Command c, AppLocalizations l10n) {
  switch (c.id) {
    case 'workbench.toggleSidebar':
      return c.title == 'Toggle Primary Sidebar' ? l10n.cmdWorkbenchToggleSidebar : null;
    case 'workbench.toggleSecondarySidebar':
      return c.title == 'Toggle Secondary Sidebar' ? l10n.cmdWorkbenchToggleSecondarySidebar : null;
    case 'workbench.toggleBottomNav':
      return c.title == 'Alt menüyü göster/gizle (mobil)' ? l10n.cmdWorkbenchToggleBottomNav : null;
    case 'workbench.keyboardShortcuts':
      return c.title == 'Klavye kısayollarını düzenle' ? l10n.cmdWorkbenchKeyboardShortcuts : null;
    case 'workbench.togglePanel':
      return c.title == 'Toggle Bottom Panel' ? l10n.cmdWorkbenchTogglePanel : null;
    case 'workbench.toggleTerminal':
      return c.title == 'Toggle Terminal' ? l10n.cmdWorkbenchToggleTerminal : null;
    case 'workbench.openExplorer':
      return c.title == 'Show Explorer' ? l10n.cmdWorkbenchOpenExplorer : null;
    case 'workbench.openSearch':
      return c.title == 'Show Search' ? l10n.cmdWorkbenchOpenSearch : null;
    case 'workbench.openScm':
      return c.title == 'Show Source Control' ? l10n.cmdWorkbenchOpenScm : null;
    case 'workbench.openAudit':
      return c.title == 'Show Audit' ? l10n.cmdWorkbenchOpenAudit : null;
    case 'workbench.openAgent':
      return c.title == 'Show Agent' ? l10n.cmdWorkbenchOpenAgent : null;
    case 'workbench.commandPalette':
      return c.title == 'Command Palette' ? l10n.commandPalette : null;
    case 'workbench.quickOpen':
      return c.title == 'Quick Open' ? l10n.quickOpen : null;
    case 'editor.closeTab':
      return c.title == 'Close Editor' ? l10n.cmdEditorCloseTab : null;
    case 'editor.nextTab':
      return c.title == 'Next Tab' ? l10n.cmdEditorNextTab : null;
    case 'editor.previousTab':
      return c.title == 'Previous Tab' ? l10n.cmdEditorPreviousTab : null;
    case 'editor.split':
      return c.title == 'Split Editor' ? l10n.cmdEditorSplit : null;
    case 'editor.openFile':
      return c.title == 'Open File' ? l10n.cmdEditorOpenFile : null;
    case 'editor.save':
      return c.title == 'Save' ? l10n.save : null;
    case 'workbench.openProblems':
      return c.title == 'Sorunları göster' ? l10n.showProblems : null;
    case 'lsp.start':
      return c.title == 'Dil sunucularını başlat' ? l10n.cmdLspStart : null;
    case 'lsp.stop':
      return c.title == 'Dil sunucularını durdur' ? l10n.cmdLspStop : null;
    case 'editor.nextProblem':
      return c.title == 'Sonraki sorun' ? l10n.cmdEditorNextProblem : null;
    case 'editor.prevProblem':
      return c.title == 'Önceki sorun' ? l10n.cmdEditorPrevProblem : null;
    case 'editor.goToDefinition':
      return c.title == 'Tanıma git' ? l10n.cmdEditorGoToDefinition : null;
    case 'editor.showHover':
      return c.title == 'Sembol bilgisini göster' ? l10n.cmdEditorShowHover : null;
    case 'editor.undo':
      return c.title == 'Undo' ? l10n.cmdEditorUndo : null;
    case 'editor.redo':
      return c.title == 'Redo' ? l10n.cmdEditorRedo : null;
    case 'editor.saveAll':
      return c.title == 'Save All' ? l10n.cmdEditorSaveAll : null;
    case 'editor.toggleWordWrap':
      return c.title == 'Toggle Word Wrap' ? l10n.cmdEditorToggleWordWrap : null;
    case 'editor.toggleLineNumbers':
      return c.title == 'Toggle Line Numbers' ? l10n.cmdEditorToggleLineNumbers : null;
    case 'editor.resetPreferences':
      return c.title == 'Reset Editor Preferences' ? l10n.cmdEditorResetPreferences : null;
    case 'agent.newSession':
      return c.title == 'New Agent Session' ? l10n.cmdAgentNewSession : null;
    case 'agent.stop':
      return c.title == 'Stop Agent' ? l10n.cmdAgentStop : null;
    case 'workspace.refresh':
      return c.title == 'Refresh Explorer' ? l10n.cmdWorkspaceRefresh : null;
    case 'git.refresh':
      return c.title == 'Git: Refresh' ? l10n.cmdGitRefresh : null;
    default:
      return null;
  }
}

String? _commandDescription(Command c, AppLocalizations l10n) {
  switch (c.id) {
    case 'workbench.toggleBottomNav':
      return c.description == 'Mobilde alt gezinme çubuğunu gizleyerek editöre alan açar' ? l10n.cmdWorkbenchToggleBottomNavDesc : null;
    case 'workbench.keyboardShortcuts':
      return c.description == 'Komutlara kısayol ata, çakışmaları gör, varsayılana dön' ? l10n.cmdWorkbenchKeyboardShortcutsDesc : null;
    case 'workbench.commandPalette':
      return c.description == 'Open the command palette (shell-owned overlay)' ? l10n.cmdWorkbenchCommandPaletteDesc : null;
    case 'workbench.quickOpen':
      return c.description == 'Open file by name (shell-owned overlay)' ? l10n.cmdWorkbenchQuickOpenDesc : null;
    case 'editor.closeTab':
      return c.description == 'Close active tab with dirty protection (shell-owned)' ? l10n.cmdEditorCloseTabDesc : null;
    case 'editor.save':
      return c.description == 'Save active editor (shell-owned; conflict UI)' ? l10n.cmdEditorSaveDesc : null;
    case 'lsp.start':
      return c.description == '.yoza/lsp.json içindeki dil sunucularını onayla ve başlat' ? l10n.cmdLspStartDesc : null;
    case 'editor.nextProblem':
      return c.description == 'Etkin dosyada imleçten sonraki hata/uyarıya git' ? l10n.cmdEditorNextProblemDesc : null;
    case 'editor.prevProblem':
      return c.description == 'Etkin dosyada imleçten önceki hata/uyarıya git' ? l10n.cmdEditorPrevProblemDesc : null;
    case 'editor.goToDefinition':
      return c.description == 'Dil sunucusu: imlecin altındaki sembolün tanımına git' ? l10n.cmdEditorGoToDefinitionDesc : null;
    case 'editor.showHover':
      return c.description == 'Dil sunucusu: imlecin altındaki sembolün bilgisi' ? l10n.cmdEditorShowHoverDesc : null;
    case 'editor.undo':
      return c.description == 'Undo last edit in active editor (shell-owned)' ? l10n.cmdEditorUndoDesc : null;
    case 'editor.redo':
      return c.description == 'Redo in active editor (shell-owned)' ? l10n.cmdEditorRedoDesc : null;
    case 'editor.saveAll':
      return c.description == 'Save all dirty editors (shell-owned)' ? l10n.cmdEditorSaveAllDesc : null;
    case 'editor.toggleWordWrap':
      return c.description == 'Toggle soft word wrap in the editor' ? l10n.cmdEditorToggleWordWrapDesc : null;
    case 'editor.toggleLineNumbers':
      return c.description == 'Show or hide editor line numbers' ? l10n.cmdEditorToggleLineNumbersDesc : null;
    case 'editor.resetPreferences':
      return c.description == 'Clear word-wrap and line-number overrides (use platform defaults)' ? l10n.cmdEditorResetPreferencesDesc : null;
    default:
      return null;
  }
}

String _commandCategory(String category, AppLocalizations l10n) {
  switch (category) {
    case 'View':
      return l10n.categoryView;
    case 'Editor':
      return l10n.categoryEditor;
    case 'Agent':
      return l10n.categoryAgent;
    case 'Git':
      return l10n.categoryGit;
    case 'Preferences':
      return l10n.categoryPreferences;
    case 'Workspace':
      return l10n.categoryWorkspace;
    case 'General':
      return l10n.categoryGeneral;
    default:
      return category;
  }
}

/// Etkinlik çubuğu / mobil gezinme etiketi (yerleşik etkinlikler çevrilir).
String localizedActivityTitle(NavigationItem item, AppLocalizations l10n) {
  if (item.id == BuiltInActivities.explorer && item.title == 'Explorer') return l10n.navExplorer;
  if (item.id == BuiltInActivities.search && item.title == 'Search') return l10n.navSearch;
  if (item.id == BuiltInActivities.scm && item.title == 'Source Control') return l10n.navScm;
  if (item.id == BuiltInActivities.runDebug && item.title == 'Run and Debug') return l10n.navRunDebug;
  if (item.id == BuiltInActivities.audit && item.title == 'Audit') return l10n.navAudit;
  if (item.id == BuiltInActivities.agent && item.title == 'Agent') return l10n.navAgent;
  return item.title;
}

/// Alt panel sekmesi etiketi.
String localizedPanelLabel(PanelViewState p, AppLocalizations l10n) {
  if (p.id == 'terminal' && p.label == 'Terminal') return l10n.terminalTitle;
  if (p.id == 'problems' && p.label == 'Problems') return l10n.panelProblems;
  if (p.id == 'output' && p.label == 'Output') return l10n.panelOutput;
  if (p.id == 'debug' && p.label == 'Debug Console') return l10n.panelDebugConsole;
  return p.label;
}

/// Yetki kataloğu etiketi / açıklaması (kataloğun Türkçe metni bilinen varsayılandır).
String localizedCapabilityLabel(CapabilityOption c, AppLocalizations l10n) {
  switch (c.id) {
    case 'terminal_execution':
      return c.label == 'Terminal' ? l10n.terminalTitle : c.label;
    case 'workspace_read':
      return c.label == 'Dosya okuma' ? l10n.capLabelWorkspaceRead : c.label;
    case 'workspace_write':
      return c.label == 'Dosya yazma' ? l10n.capLabelWorkspaceWrite : c.label;
    case 'workspace_mutate':
      return c.label == 'Dosya silme/taşıma' ? l10n.capLabelWorkspaceMutate : c.label;
    case 'wasm_execution':
      return c.label == 'WASM' ? l10n.capLabelWasmExecution : c.label;
    case 'task_execution':
      return c.label == 'Görev kuyruğu' ? l10n.capLabelTaskExecution : c.label;
    case 'log_read':
      return c.label == 'Log okuma' ? l10n.capLabelLogRead : c.label;
    case 'github_access':
      return c.label == 'GitHub' ? l10n.githubTitle : c.label;
    case 'workflow_execution':
      return c.label == 'Workflow' ? l10n.workflowTitle : c.label;
    case 'remote_execution':
      return c.label == 'Uzak düğüm' ? l10n.capLabelRemoteExecution : c.label;
    case 'ai_reasoning':
      return c.label == 'AI akıl yürütme' ? l10n.capLabelAiReasoning : c.label;
    default:
      return c.label;
  }
}

String localizedCapabilityDescription(CapabilityOption c, AppLocalizations l10n) {
  switch (c.id) {
    case 'terminal_execution':
      return c.description == 'Cihazda komut çalıştırır. Güvenli okuma komutları (ör. git status) onaysız çalışır; diğerleri Bekleyen Onaylar\'a düşer. sh/python gibi yorumlayıcılar her zaman reddedilir.' ? l10n.capDescTerminalExecution : c.description;
    case 'workspace_read':
      return c.description == 'Çalışma alanındaki dosyaları okur, listeler ve arar; git durumunu görür. Alan dışına çıkamaz. .git içeriğini okumak ayrıca onay ister.' ? l10n.capDescWorkspaceRead : c.description;
    case 'workspace_write':
      return c.description == 'Çalışma alanında dosya/klasör oluşturur, dosya yazar ve düzenler. Alan dışına ve .git içine yazamaz.' ? l10n.capDescWorkspaceWrite : c.description;
    case 'workspace_mutate':
      return c.description == 'Çalışma alanında dosya ve klasörleri yeniden adlandırır veya SİLER. Her işlem Bekleyen Onaylar\'a düşer.' ? l10n.capDescWorkspaceMutate : c.description;
    case 'wasm_execution':
      return c.description == 'Kayıtlı WASM modüllerini / script\'leri çalıştırır.' ? l10n.capDescWasmExecution : c.description;
    case 'task_execution':
      return c.description == 'WASM modülü kaydeder, görev gönderir, durumunu sorgular, iptal eder veya yeniden gönderir. Yalnızca agent kökenli görevleri görür; kayıt, gönderme ve yeniden gönderme Bekleyen Onaylar\'a düşer.' ? l10n.capDescTaskExecution : c.description;
    case 'log_read':
      return c.description == 'Sistem loglarını ve agent\'ın kendi görevlerinin loglarını okur.' ? l10n.capDescLogRead : c.description;
    case 'github_access':
      return c.description == 'GitHub Actions\'ta workflow ve çalıştırma durumunu, başarısız adım loglarını okur; workflow tetikler (tetikleme Bekleyen Onaylar\'a düşer). Önce Ayarlar → GitHub bağlantısı gerekir.' ? l10n.capDescGithubAccess : c.description;
    case 'workflow_execution':
      return c.description == 'Workflow başlatabilir.' ? l10n.capDescWorkflowExecution : c.description;
    case 'remote_execution':
      return c.description == 'Cluster\'daki diğer düğümlerde iş çalıştırabilir.' ? l10n.capDescRemoteExecution : c.description;
    case 'ai_reasoning':
      return c.description == 'AI sağlayıcısını çağırabilen araçlara izin verir.' ? l10n.capDescAiReasoning : c.description;
    default:
      return c.description;
  }
}

/// Kimlikten yerelleştirilmiş etiket (bilinmeyen kimlik olduğu gibi döner).
String localizedCapabilityLabelById(String id, AppLocalizations l10n) {
  for (final c in kAgentCapabilities) {
    if (c.id == id) return localizedCapabilityLabel(c, l10n);
  }
  return id;
}

/// "Yetki yok" / "Terminal, WASM" — yerelleştirilmiş.
String localizedCapabilitySummary(Iterable<String> ids, AppLocalizations l10n) {
  final labels = [
    for (final c in kAgentCapabilities)
      if (ids.contains(c.id)) localizedCapabilityLabel(c, l10n),
  ];
  return labels.isEmpty ? l10n.noPermissions : labels.join(', ');
}

/// Plan düğümü başlığı. Yerleşik özet başlıkları (`agent_audit_projection`)
/// çevrilir; araç adımlarından gelen dinamik başlıklar olduğu gibi gösterilir.
String localizedTaskTitle(String title, AppLocalizations l10n) {
  const awaiting = ' — onay bekliyor';
  switch (title) {
    case 'Cevap hazırlandı':
      return l10n.planAnswerReady;
    case 'Görev başarısız':
      return l10n.planTaskFailed;
    case 'Görev iptal edildi':
      return l10n.planTaskCancelled;
    case 'Plan hazırlanıyor':
      return l10n.planPreparing;
    case 'Sonraki adım planlanıyor':
      return l10n.planNextStep;
  }
  if (title.endsWith(awaiting)) {
    return l10n.stepAwaitingApproval(
      title.substring(0, title.length - awaiting.length),
    );
  }
  return title;
}

/// Araç etkinliği özeti: yalnızca yerleşik "Onay bekliyor: araç" yedek metni
/// çevrilir; sunucudan gelen özetler olduğu gibi kalır.
String localizedActivitySummary(String summary, AppLocalizations l10n) {
  const prefix = 'Onay bekliyor: ';
  if (summary.startsWith(prefix)) {
    return l10n.awaitingApprovalTool(summary.substring(prefix.length));
  }
  return summary;
}
