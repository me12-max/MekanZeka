export '../editor/editor_document.dart' show SaveResult, SaveConflict, SaveResultKind;

import 'dart:async';

import '../core/app_error.dart';
import '../editor/editor_document.dart' show SaveResult;

import '../commands/built_in_commands.dart';
import '../commands/command_executor.dart';
import '../commands/command_registry.dart';
import '../editor/editor_controller.dart';
import '../editor/editor_session.dart';
import '../navigation/navigation_item.dart';
import '../navigation/navigation_state.dart';
import '../state/agent_state.dart';
import '../state/app_state.dart';
import '../state/problems_state.dart';
import '../ui/design/foundation/icons.dart';
import 'services/agent_service.dart';
import 'services/audit_service.dart';
import 'services/frb_agent_service.dart';
import 'services/frb_audit_service.dart';
import 'services/frb_git_service.dart';
import 'services/frb_remote_service.dart';
import 'services/frb_task_service.dart';
import 'services/frb_terminal_service.dart';
import 'services/frb_wasm_service.dart';
import 'services/frb_workflow_service.dart';
import 'services/frb_workspace_service.dart';
import 'services/git_service.dart';
import 'services/lsp_models.dart';
import 'services/remote_service.dart';
import 'services/service_locator.dart';
import 'services/stub_workspace_service.dart';
import 'services/task_service.dart';
import 'services/terminal_service.dart';
import 'services/wasm_service.dart';
import 'services/workflow_service.dart';
import 'services/workspace_service.dart';
import 'persistence.dart';
import 'services/workspace_watch_bus.dart';
// Stub* types live next to their abstract interfaces (except workspace).

import '../core/app_log.dart';
/// Application composition root.
///
/// Default backends are Frb* services (AetherApi → FRB → Rust). Pass Stub*
/// implementations in tests. All Rust-facing I/O is reached only through
/// [ServiceLocator]; UI layers must not import AetherApi directly.


class AetherApplication {
  AetherApplication({
    WorkspaceService? workspace,
    GitService? git,
    AgentService? agent,
    TerminalService? terminal,
    TaskService? task,
    WorkflowService? workflow,
    AuditService? audit,
    RemoteService? remote,
    WasmService? wasm,
    bool useFrbWorkspace = true,
  }) {
    final ws = workspace ??
        (useFrbWorkspace ? FrbWorkspaceService() : StubWorkspaceService());

    // When useFrbWorkspace is false (tests), default remaining backends to stubs.
    final useFrb = useFrbWorkspace;
    services = ServiceLocator(
      workspace: ws,
      git: git ?? (useFrb ? FrbGitService() : StubGitService()),
      agent: agent ?? (useFrb ? FrbAgentService() : StubAgentService()),
      terminal:
          terminal ?? (useFrb ? FrbTerminalService() : StubTerminalService()),
      task: task ?? (useFrb ? FrbTaskService() : StubTaskService()),
      workflow:
          workflow ?? (useFrb ? FrbWorkflowService() : StubWorkflowService()),
      audit: audit ?? (useFrb ? FrbAuditService() : StubAuditService()),
      remote: remote ?? (useFrb ? FrbRemoteService() : StubRemoteService()),
      wasm: wasm ?? (useFrb ? FrbWasmService() : StubWasmService()),
    );

    registry.registerAll(builtInCommands());
    executor = CommandExecutor(registry);
    editorSession = EditorSession();

    state = AppState(
      workspace: services.workspace.state,
      git: services.git.state,
      agent: services.agent.state,
      terminal: services.terminal.state,
      navigation: NavigationState(
        items: _defaultNavItems,
        activeId: BuiltInActivities.explorer,
      ),
    );

    _bindServiceSync();
  }

  late final ServiceLocator services;
  final CommandRegistry registry = CommandRegistry();
  late final CommandExecutor executor;
  late final EditorSession editorSession;
  final WorkbenchPersistence persistence = WorkbenchPersistence();
  final WorkspaceWatchBus watchBus = WorkspaceWatchBus();
  final List<void Function(WorkspaceChangeEvent)> _watchListeners = [];

  AppState state = const AppState();

  final List<void Function(AppState)> _listeners = [];
  final List<StreamSubscription<dynamic>> _subs = [];

  static final _defaultNavItems = <NavigationItem>[
    const NavigationItem(
        id: BuiltInActivities.explorer,
        title: 'Explorer',
        icon: AetherIcons.files,
        order: 10),
    const NavigationItem(
        id: BuiltInActivities.search,
        title: 'Search',
        icon: AetherIcons.search,
        order: 20),
    const NavigationItem(
        id: BuiltInActivities.scm,
        title: 'Source Control',
        icon: AetherIcons.branch,
        order: 30),
    const NavigationItem(
        id: BuiltInActivities.runDebug,
        title: 'Run and Debug',
        icon: AetherIcons.play,
        order: 40),
    const NavigationItem(
        id: BuiltInActivities.audit,
        title: 'Audit',
        icon: AetherIcons.audit,
        order: 45),
    const NavigationItem(
        id: BuiltInActivities.agent,
        title: 'Agent',
        icon: AetherIcons.agent,
        order: 50),
  ];

  // ── Agent bitince çalışma alanını yenile ──────────────────────────────
  // Agent araçları (terminal `rm`, workspace yazma/silme) dosyaları değiştirir.
  // Explorer'ın güncel kalması dosya izleyicisine bağlı kalmasın: bir oturum
  // sonlanma durumuna GEÇTİĞİNDE (geri yüklenenler hariç) çalışma alanı ve git
  // yenilenir. Art arda bitenler tek yenilemede birleşir.
  static const _terminalAgentStatuses = {
    'completed',
    'failed',
    'denied',
    'cancelled',
  };
  final _agentStatusById = <String, String>{};
  Timer? _agentRefreshTimer;

  void _onAgentState(AgentWorkbenchState a) {
    var finishedNow = false;
    for (final s in a.sessions) {
      final prev = _agentStatusById[s.id];
      if (prev != null &&
          prev != s.status &&
          _terminalAgentStatuses.contains(s.status)) {
        finishedNow = true;
      }
      _agentStatusById[s.id] = s.status;
    }
    if (!finishedNow) return;
    _agentRefreshTimer?.cancel();
    _agentRefreshTimer = Timer(const Duration(milliseconds: 300), () {
      services.workspace.refresh().catchError((Object e, StackTrace st) {
        AppLog.warn('Agent sonrası çalışma alanı yenilenemedi', e, st);
      });
      services.git.refresh().catchError((Object e, StackTrace st) {
        AppLog.fine('Agent sonrası git yenilenemedi', e, st);
      });
    });
  }

  void _bindServiceSync() {
    _subs.add(services.workspace.changes.listen((ws) {
      updateState((s) => s.copyWith(workspace: ws));
    }));
    _subs.add(services.git.changes.listen((g) {
      updateState((s) => s.copyWith(git: g));
    }));
    _subs.add(services.agent.changes.listen((a) {
      updateState((s) => s.copyWith(agent: a));
      _onAgentState(a);
    }));
    _subs.add(services.terminal.changes.listen((t) {
      updateState((s) => s.copyWith(terminal: t));
    }));
  }

  /// Call after Rust runtime is ready to bind workspace root + first listing.
  void addWatchListener(void Function(WorkspaceChangeEvent) listener) =>
      _watchListeners.add(listener);

  void removeWatchListener(void Function(WorkspaceChangeEvent) listener) =>
      _watchListeners.remove(listener);

  void addListener(void Function(AppState) listener) => _listeners.add(listener);

  void removeListener(void Function(AppState) listener) =>
      _listeners.remove(listener);

  int _revision = 0;

  /// [touch] her çağrıldığında artar. Durum nesnesi değişmese de (ör. editör
  /// tamponu "dirty" oldu) `watchRevision: true` olan seçiciler yenilenir.
  int get revision => _revision;

  /// Durum dilimleri değişmeden arayüzü yenilemek için (mutable editör
  /// tamponları vb.). `updateState((s) => s)` yerine bunu kullan.
  void touch() => updateState((s) => s);

  void updateState(AppState Function(AppState) updater) {
    final prev = state;
    state = updater(prev);
    if (state.navigation.items.isEmpty) {
      state = state.copyWith(
        navigation: state.navigation.copyWith(items: _defaultNavItems),
      );
    }
    // `updateState((s) => s)` = "arayüzü yenile" (ör. editör tamponu değişti,
    // AppState aynı). Revision artar; `watchRevision` seçiciler yenilenir.
    if (identical(prev, state)) _revision++;
    for (final l in List.of(_listeners)) {
      l(state);
    }
    // Yalnızca kalıcı olan dilimler değiştiyse kaydet (terminal çıktısı,
    // agent poll'u vb. her olayda debounce zamanlayıcısını sıfırlamasın).
    if (_layoutChanged(prev, state)) persistence.scheduleSave(state);
  }

  static bool _layoutChanged(AppState a, AppState b) =>
      !identical(a.workbench, b.workbench) ||
      !identical(a.navigation, b.navigation) ||
      !identical(a.editor, b.editor) ||
      !identical(a.panel, b.panel);

  /// Restore layout + tab paths, then re-open documents from workspace.
  /// Önceki oturumlardan kalan agent çalıştırma geçmişini geri yükle.
  /// Başarısızlık açılışı engellemez.
  Future<void> initializeWorkspace() async {
    AppLog.breadcrumb('workspace.init.start');
    final ws = services.workspace;
    if (ws is FrbWorkspaceService) {
      await ws.bindRuntimeRoot();
    } else {
      await ws.refresh();
    }
    await watchBus.start();
    _subs.add(watchBus.events.listen((ev) {
      for (final l in List.of(_watchListeners)) {
        l(ev);
      }
      // Refresh explorer on structural changes
      if (ev.kind == WorkspaceChangeKind.created ||
          ev.kind == WorkspaceChangeKind.removed ||
          ev.kind == WorkspaceChangeKind.renamed) {
        unawaited(services.workspace.refresh());
      }
    }));
    try {
      await services.git.refresh();
      if (ws is FrbWorkspaceService && services.git is FrbGitService) {
        ws.gitDecorations = (services.git as FrbGitService).decorationMap();
        await ws.refresh();
      }
    } catch (e, st) {
      // Git optional when not a repo
      AppLog.fine('Git başlangıç yenilemesi atlandı', e, st);
    }
  }

  /// Expand/collapse folder and reload tree (lazy children via FRB listDir).
  Future<void> toggleFolder(String path) async {
    final ws = services.workspace;
    final next = ws.state.toggleExpanded(path);
    if (ws is FrbWorkspaceService) {
      // Apply expanded set then refresh tree.
      ws.state; // current
      // Refresh rebuilds children for expanded paths only.
      // First push expanded set into service state via refresh path:
      await _setExpandedAndRefresh(ws, next.expandedPaths);
    } else {
      updateState((s) => s.copyWith(workspace: next));
    }
  }

  Future<void> _setExpandedAndRefresh(
    FrbWorkspaceService ws,
    Set<String> expanded,
  ) async {
    // FrbWorkspaceService reads expandedPaths from its own state during _listTree.
    // We mirror expanded into AppState first, then call a targeted refresh.
    updateState((s) => s.copyWith(
          workspace: s.workspace.copyWith(expandedPaths: expanded),
        ));
    // Sync expanded into service-held state by openFolder-style emit:
    // simplest: temporarily rely on AppState.expandedPaths being same —
    // FrbWorkspaceService uses _state.expandedPaths. Update via public API:
    await ws.applyExpanded(expanded);
    await ws.refresh();
  }

  Future<void> openFile(String path, {bool preview = false}) async {
    final doc = await services.workspace.openFile(path);
    editorSession.open(doc);
    updateState(
        (s) => s.copyWith(editor: s.editor.openFile(path, preview: preview)));
    _watchBuffer(path);
    unawaited(refreshProblems(path));
  }

  // ── Yazarken sorunlar (kaydedilmemiş metin) ───────────────────────────
  final _bufferWatch = <String, (EditorController, void Function())>{};
  final _bufferTimers = <String, Timer>{};

  void _watchBuffer(String path) {
    final c = editorSession.controllerFor(path);
    if (c == null) return;
    final existing = _bufferWatch[path];
    if (existing != null && identical(existing.$1, c)) return;
    if (existing != null) existing.$1.removeContentListener(existing.$2);
    void listener() => _scheduleBufferLint(path);
    _bufferWatch[path] = (c, listener);
    c.addContentListener(listener);
  }

  void _scheduleBufferLint(String path) {
    _bufferTimers[path]?.cancel();
    _bufferTimers[path] = Timer(const Duration(milliseconds: 600), () async {
      _bufferTimers.remove(path);
      final c = editorSession.controllerFor(path);
      if (c == null) return;
      try {
        final items =
            await services.workspace.problemsForText(path, c.document.content);
        if (editorSession.controllerFor(path) == null) return;
        _setProblemsFor(path, items);
      } catch (e, st) {
        AppLog.fine('Sorunlar (metin) hesaplanamadı: $path', e, st);
      }
    });
  }

  /// Dosyanın sorunlarını yeniden hesaplayıp `ProblemsState`e yazar (yalnızca o
  /// dosyanın satırları değişir). Yardımcı işlevdir: hata editörü etkilemez.
  Future<void> refreshProblems(String path) async {
    try {
      final items = await services.workspace.problems(path);
      _setProblemsFor(path, items);
    } catch (e, st) {
      AppLog.fine('Sorunlar yenilenemedi: $path', e, st);
    }
    _scheduleLspFollowUp(path);
  }

  // ── Dil sunucuları (Faz 5c) ──────────────────────────────────────────

  /// En az bir dil sunucusu başarıyla başlatıldı mı?
  bool get lspActive => _lspActive;
  bool _lspActive = false;
  final _lspTimers = <String, List<Timer>>{};

  /// Sunucu tanıları didOpen/didChange'den SONRA asenkron gelir; ilk sorgu
  /// onları kaçırır. Sunucu etkinse aynı dosya kısa gecikmelerle yeniden okunur.
  void _scheduleLspFollowUp(String path) {
    if (!_lspActive) return;
    for (final t in _lspTimers.remove(path) ?? const <Timer>[]) {
      t.cancel();
    }
    _lspTimers[path] = [
      for (final ms in const [1200, 3500])
        Timer(Duration(milliseconds: ms), () async {
          if (!_lspActive || editorSession.controllerFor(path) == null) return;
          try {
            _setProblemsFor(path, await services.workspace.problems(path));
          } catch (e, st) {
            AppLog.fine('LSP takip sorgusu başarısız: $path', e, st);
          }
        }),
    ];
  }

  /// `.yoza/lsp.json` tanımları (çalıştırmaz). Hata/yoksa boş.
  Future<List<LspConfigEntry>> pendingLspConfig() async {
    lspConfigError = null;
    try {
      return await services.workspace.lspConfigPreview();
    } catch (e, st) {
      lspConfigError = reportError(e, st, where: 'LSP yapılandırması');
      return const [];
    }
  }

  /// Son `pendingLspConfig` çağrısındaki yapılandırma hatası (yoksa `null`).
  String? lspConfigError;

  /// Sunucuları başlatır; ancak kullanıcı onayından sonra çağrılmalıdır.
  Future<List<LspStartResult>> startLanguageServers() async {
    try {
      final r = await services.workspace.lspStart();
      _lspActive = r.any((e) => e.ok);
      if (_lspActive) {
        // Açık dosyaların sorunlarını yenile (takip sorguları dahil).
        for (final p in _bufferWatch.keys.toList()) {
          unawaited(refreshProblems(p));
        }
      }
      return r;
    } catch (e, st) {
      _lspActive = false;
      return [LspStartResult(name: 'lsp', ok: false, detail: reportError(e, st, where: 'LSP başlatma'))];
    }
  }

  Future<void> stopLanguageServers() async {
    _lspActive = false;
    for (final ts in _lspTimers.values) {
      for (final t in ts) {
        t.cancel();
      }
    }
    _lspTimers.clear();
    try {
      await services.workspace.lspStop();
    } catch (e, st) {
      AppLog.warn('LSP durdurulamadı', e, st);
    }
  }

  /// Kapatılan dosyanın sorunlarını listeden kaldırır.
  void clearProblems(String path) => _setProblemsFor(path, const []);

  void _setProblemsFor(String path, List<ProblemItem> items) {
    updateState((s) {
      // Aynı dosyanın eski satırları ve artık açık olmayan dosyaların sorunları atılır.
      final kept = [
        for (final p in s.problems.items)
          if (p.path != path &&
              (p.path == null || editorSession.controllerFor(p.path!) != null))
            p,
      ];
      if (kept.length == s.problems.items.length && items.isEmpty) return s;
      final next = s.problems.copyWith(items: [...kept, ...items]);
      return s.copyWith(
        problems: next,
        panel: s.panel.setBadge('problems', next.items.length),
      );
    });
  }

  Future<SaveResult> saveFile(String path, {bool force = false}) async {
    final controller = editorSession.controllerFor(path);
    if (controller == null) {
      return SaveResult.error('No open document: $path');
    }
    // Editör yazımı belgeye kısa gecikmeyle aktarır; kaydetmeden önce tamamla.
    controller.flush();
    // Yazılan metnin anlık kopyası: await sırasında yazılanlar kirli kalmalı.
    final savedSnapshot = controller.document.content;
    // Kaydetme sürerken dosya izleyici kendi yazımızı "dışarıdan değişiklik"
    // olarak bildirir; bu süre boyunca [hasExternalChange] false döner.
    _saving.add(path);
    try {
      final result =
          await services.workspace.save(controller.document, force: force);
      if (result.isOk) {
        controller.markSaved(
          workspaceVersion: result.newVersion,
          savedContent: savedSnapshot,
        );
        touch(); // dirty indicator refresh
        unawaited(refreshProblems(path));
      }
      return result;
    } finally {
      _saving.remove(path);
    }
  }

  final _saving = <String>{};

  /// İzleyici olayından sonra: diskteki sürüm editörün bildiğinden gerçekten
  /// farklı mı? Kendi kaydımızın yankısı (sürüm aynı) dış değişiklik değildir.
  /// Doğrulanamıyorsa (FRB dışı servis) temkinli olarak `true` döner.
  Future<bool> hasExternalChange(String path) async {
    if (_saving.contains(path)) return false;
    final c = editorSession.controllerFor(path);
    if (c == null) return false;
    final ws = services.workspace;
    if (ws is! FrbWorkspaceService) return true;
    final events = await ws.checkVersions({path: c.document.workspaceVersion});
    // Kayıt, sürüm kontrolü sırasında tamamlanmış olabilir.
    if (_saving.contains(path)) return false;
    return events.isNotEmpty;
  }

  Future<void> saveAll() async {
    for (final c in editorSession.dirty) {
      await saveFile(c.path);
    }
  }

  Future<void> restoreAgentSessions() async {
    try {
      await services.agent.restoreSessions();
    } catch (e, st) {
      AppLog.warn('Agent geçmişi geri yüklenemedi', e, st);
    }
  }

  Future<void> restoreLayout() async {
    final saved = await persistence.load();
    if (saved == null) return;

    updateState((s) => s.copyWith(
          workbench: saved.workbench,
          navigation: s.navigation.copyWith(
            activeId: saved.navigation.activeId,
          ),
          editor: saved.editor,
          panel: saved.panel,
        ));

    // Rehydrate document buffers for restored tabs
    for (final g in saved.editor.groups) {
      for (final t in g.tabs) {
        try {
          final doc = await services.workspace.openFile(t.path);
          editorSession.open(doc);
        } catch (e, st) {
          // File may have been deleted
          AppLog.warn('Sekme geri yüklenemedi: ${t.path}', e, st);
        }
      }
    }
  }


  /// Save and return result for UI to present conflict dialog.
  Future<SaveResult> saveFileWithPolicy(
    String path, {
    bool force = false,
  }) =>
      saveFile(path, force: force);

  /// Reload open document from workspace (conflict → Reload).
  Future<void> reloadFile(String path) async {
    final doc = await services.workspace.openFile(path);
    final c = editorSession.controllerFor(path);
    if (c != null) {
      c.reloadFromExternal(doc.content, doc.workspaceVersion);
    } else {
      editorSession.open(doc);
    }
    touch();
    unawaited(refreshProblems(path));
  }

  /// Poll disk versions for all open editors (external change detection).
  Future<List<String>> detectExternalChanges() async {
    final ws = services.workspace;
    if (ws is! FrbWorkspaceService) return const [];
    final expected = <String, String>{
      for (final c in editorSession.all)
        c.path: c.document.workspaceVersion,
    };
    if (expected.isEmpty) return const [];
    final events = await ws.checkVersions(expected);
    return [
      for (final e in events)
        if (e.kind == WorkspaceChangeKind.modified ||
            e.kind == WorkspaceChangeKind.removed)
          e.path,
    ];
  }

  void dispose() {
    for (final t in _bufferTimers.values) {
      t.cancel();
    }
    _bufferTimers.clear();
    for (final ts in _lspTimers.values) {
      for (final t in ts) {
        t.cancel();
      }
    }
    _lspTimers.clear();
    _agentRefreshTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _listeners.clear();
    _watchListeners.clear();
    persistence.dispose();
    watchBus.dispose();
    services.dispose();
  }
}

// Re-export for callers that need SaveResult type.
