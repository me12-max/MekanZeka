part of 'aether_workbench.dart';

/// Watch / conflict dialogs, command dispatch, open & save — shell-owned UI.
mixin _WorkbenchActions on State<AetherWorkbench> {
  AetherApplication get _app => widget.app;
  AppState get _state;
  // ignore: unused_element
  _OverlayKind get _overlay;
  // ignore: unused_element
  set _overlay(_OverlayKind value);
  bool get _externalDialogOpen;
  set _externalDialogOpen(bool value);
  ValueNotifier<bool> get _bottomNavCollapsed;
  void _update(AppState Function(AppState) updater);
  Widget _sel<T>(
    T Function(AppState) selector,
    Widget Function(AppState) build, {
    bool watchRevision = false,
  });
  void _showAgentPanel();
  void _showProblemsPanel();
  // ignore: unused_element
  CommandContext get _ctx;

  /// Kullanıcı tuş atamaları + son kullanılan komutlar (kalıcı).
  final KeymapController _keys = KeymapController();

  @override
  void initState() {
    super.initState();
    _keys.addListener(_onKeys);
    unawaited(_keys.load());
  }

  @override
  void dispose() {
    _keys.removeListener(_onKeys);
    _keys.dispose();
    super.dispose();
  }

  void _onKeys() {
    if (mounted) setState(() {}); // bağlamalar yeniden kurulur
  }

  Map<ShortcutActivator, VoidCallback> _shortcutBindings() =>
      workbenchShortcutBindings(
        keymap: _keys.keymap,
        run: (id) => unawaited(_run(id)),
        onEscapeOverlay: () {
          if (_overlay != _OverlayKind.none) {
            setState(() => _overlay = _OverlayKind.none);
          }
        },
      );

  /// Çalışma alanında `.yoza/lsp.json` varsa, komutları göstererek onay ister;
  /// onaylanırsa sunucuları başlatır ve sonucu kısaca bildirir. Oturum başına bir
  /// kez sorar (reddedilirse bir sonraki açılışta yine sorulur).
  Future<void> _offerLanguageServers({bool manual = false}) async {
    final entries = await _app.pendingLspConfig();
    if (!mounted) return;
    final err = _app.lspConfigError;
    if (err != null) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text('.yoza/lsp.json: $err')));
      return;
    }
    if (entries.isEmpty) {
      if (manual) {
        // Neden bulunamadığını göster: uygulamanın çalışma alanı kökü.
        String root = '?';
        try {
          root = await _app.services.workspace.rootPath();
        } catch (e, st) {
          AppLog.fine('Çalışma alanı kökü okunamadı (yalnızca ipucu)', e, st);
        }
        if (!mounted) return;
        _toast('Etkin sunucu tanımı yok. Çalışma alanı kökü: $root\n'
            'Dosya: <kök>/.yoza/lsp.json');
      }
      return;
    }
    final ok = await LspStartDialog.show(context, entries: entries);
    if (ok != true || !mounted) return;
    final results = await _app.startLanguageServers();
    if (!mounted) return;
    setState(() {}); // durum çubuğundaki LSP göstergesi
    final good = results.where((r) => r.ok).map((r) => r.name).toList();
    final bad = results.where((r) => !r.ok).toList();
    final msg = [
      if (good.isNotEmpty) 'Dil sunucusu çalışıyor: ${good.join(', ')}',
      for (final b in bad) '${b.name} başlatılamadı: ${b.detail}',
    ].join('\n');
    if (msg.isEmpty) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(msg)));
  }

  String? get _activePath => _state.editor.activeGroup.activeTab?.path;

  /// Editör alanı + (klavye açıkken) mobil aksesuar çubuğu.
  Widget _editorArea() => AetherEditorAccessoryHost(
        resolveController: () {
          final p = _activePath;
          return p == null ? null : _app.editorSession.controllerFor(p);
        },
        onRunCommand: (id) => unawaited(_run(id)),
        child: _sel(
          (s) => (s.editor, s.problems),
          (s) => AetherEditorArea(
            state: s,
            onStateUpdate: _update,
            editorSession: widget.app.editorSession,
            onSave: _saveFile,
          ),
          watchRevision: true,
        ),
      );

  void _toast(String msg) =>
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _lspGoToDefinition() async {
    final path = _activePath;
    if (path == null) return;
    final locs = await _app.lspDefinitionAtCursor(path);
    if (!mounted) return;
    if (locs.isEmpty) {
      _toast(_app.lspActive
          ? 'Tanım bulunamadı.'
          : 'Tanıma gitmek için dil sunucusu gerekir (.yoza/lsp.json).');
      return;
    }
    final l = locs.first;
    await _openProblem(ProblemItem(
      id: 'def',
      message: '',
      severity: ProblemSeverity.hint,
      path: l.path,
      line: l.line,
      column: l.column,
    ));
    if (locs.length > 1 && mounted) _toast('${locs.length} tanım bulundu; ilki açıldı.');
  }

  /// F8 / Shift+F8: etkin dosyada imleçten sonraki/önceki sorunu aç.
  void _stepProblem({required bool forward}) {
    final path = _activePath;
    if (path == null) return;
    final cur = _app.editorSession.controllerFor(path)?.cursor;
    final p = stepProblem(
      _state.problems.items,
      path: path,
      line: (cur?.line ?? 0) + 1,
      column: (cur?.column ?? 0) + 1,
      forward: forward,
    );
    if (p == null) {
      _toast('Bu dosyada sorun yok.');
      return;
    }
    unawaited(_openProblem(p));
    final where = 'Satır ${p.line}${p.column != null ? ':${p.column}' : ''}';
    _toast('$where — ${p.message}');
  }

  Future<void> _lspShowHover() async {
    final path = _activePath;
    if (path == null) return;
    final text = await _app.lspHoverAtCursor(path);
    if (!mounted) return;
    if (text == null) {
      _toast(_app.lspActive
          ? 'Bu konum için bilgi yok.'
          : 'Sembol bilgisi için dil sunucusu gerekir (.yoza/lsp.json).');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: SingleChildScrollView(child: SelectableText(text)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.l10n.close),
          ),
        ],
      ),
    );
  }

  /// Seçilen sorunu agent'a düzelttirir: oturum yoksa açar, yalnızca okuma/yazma
  /// yetkisiyle hedefi gönderir ve agent panelini gösterir.
  Future<void> _fixWithAgent(ProblemItem p) async {
    final agent = _app.services.agent;
    try {
      var id = agent.state.activeSessionId;
      if (id == null) {
        final s = await agent.newSession(title: 'Sorun düzeltme');
        id = s.id;
        await agent.setActiveSession(id);
      }
      _showAgentPanel();
      unawaited(
        agent
            .sendMessage(
              id,
              fixPromptFor(p),
              capabilities: const ['workspace_read', 'workspace_write'],
            )
            .catchError((_) {}),
      );
    } catch (e, st) {
      AppLog.fine('LSP oturumu açılamadı', e, st);
      // Oturum açılamadı: sessizce vazgeç (Problems listesi etkilenmez).
    }
  }

  /// Mobilde sorun listesini alttan açar (alt panel mobilde yok).
  void _showMobileProblems() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final t = AetherThemeTokens.of(ctx);
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.55,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  context.l10n.problemsTitle,
                  style: AetherTypography.uiBody.copyWith(
                    color: t.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: AppStateSelector<ProblemsState>(
                  app: _app,
                  selector: (s) => s.problems,
                  builder: (_, s) => AetherProblemsList(
                    problems: s.problems,
                    onOpen: (p) {
                      Navigator.of(ctx).pop();
                      unawaited(_openProblem(p));
                    },
                    onFixWithAgent: (p) {
                      Navigator.of(ctx).pop();
                      unawaited(_fixWithAgent(p));
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Problems satırına dokunma: dosyayı aç, imleci o satıra götür.
  Future<void> _openProblem(ProblemItem p) async {
    final path = p.path;
    if (path == null) return;
    AppLog.breadcrumb('openFile');
      await _app.openFile(path);
    final c = _app.editorSession.controllerFor(path);
    final line = (p.line ?? 1) - 1;
    final col = (p.column ?? 1) - 1;
    // Editör bileşeni yeni açıldıysa bağlanması için bir kare bekle.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    c?.reveal(line < 0 ? 0 : line, col < 0 ? 0 : col);
  }

  void _onWatchEvent(dynamic event) {
    final path = event.path as String?;
    if (path == null) return;
    final c = _app.editorSession.controllerFor(path);
    if (c == null) return;
    // Open buffer may be stale — offer reload via existing conflict dialog path
    unawaited(
      _handleExternalPath(
        path,
        removed: event.kind == WorkspaceChangeKind.removed,
      ),
    );
  }

  /// Aynı anda tek diyalog: art arda gelen izleyici olayları (ör. agent bir
  /// dosyayı silip yeniden yazarken) diyalogları üst üste yığmasın.
  Future<void> _handleExternalPath(String path, {bool removed = false}) async {
    final c = _app.editorSession.controllerFor(path);
    if (c == null || !mounted || _externalDialogOpen) return;
    // Kendi kaydımızın izleyici yankısı diyalog açmamalı: yalnızca diskteki
    // sürüm editörün bildiğinden gerçekten farklıysa sor (silinme her zaman sorulur).
    if (!removed && !await _app.hasExternalChange(path)) return;
    if (!mounted || _externalDialogOpen) return;
    // Henüz belgeye aktarılmamış yazım varsa önce aktar (dirty doğru olsun).
    c.flush();
    // Yerel düzenleme YOKSA kaybedilecek bir şey de yok: sormadan yeniden yükle
    // (agent açık dosyayı değiştirince her seferinde diyalog çıkmasın). Silinme
    // ve yerel düzenleme varken eskisi gibi sorulur.
    if (!removed && !c.isDirty) {
      await _app.reloadFile(path);
      if (mounted) setState(() {});
      return;
    }
    _externalDialogOpen = true;
    try {
      final resolution = await SaveConflictDialog.show(
        context,
        conflict: SaveConflict(
          path: path,
          editorVersion: c.document.workspaceVersion,
          workspaceVersion: 'disk',
          message: removed ? 'Dosya diskten silindi.' : 'Dosya diskte değişti.',
        ),
        isExternal: true,
        isRemoved: removed,
      );
      if (!mounted) return;
      if (resolution == ConflictResolution.reload) {
        await _app.reloadFile(path);
        setState(() {});
      }
    } finally {
      _externalDialogOpen = false;
    }
  }

  /// Single entry for menu, shortcut, and palette — same behaviour everywhere.
  Future<void> _run(String commandId, {Map<String, Object?> args = const {}}) async {
    if (commandId != 'workbench.commandPalette') _keys.recordUsed(commandId);
    // Overlay commands are owned by the shell (need setState / focus).
    if (commandId == 'workbench.commandPalette') {
      setState(() => _overlay = _OverlayKind.commandPalette);
      return;
    }
    if (commandId == 'workbench.quickOpen') {
      setState(() => _overlay = _OverlayKind.quickOpen);
      return;
    }
    // Editor commands that need session / conflict UI stay in the shell.
    if (commandId == 'editor.save') {
      final tab = _state.editor.activeGroup.activeTab;
      if (tab != null) await _saveFile(tab.path);
      return;
    }
    if (commandId == 'editor.saveAll') {
      for (final c in _app.editorSession.dirty) {
        await _saveFile(c.path);
      }
      return;
    }
    if (commandId == 'workbench.openProblems') {
      if (layoutModeOf(context) == AetherLayoutMode.mobile) {
        _showMobileProblems();
      } else {
        _showProblemsPanel();
      }
      return;
    }
    if (commandId == 'lsp.start') {
      await _offerLanguageServers(manual: true);
      return;
    }
    if (commandId == 'workbench.keyboardShortcuts') {
      await showKeybindings(context, registry: _app.registry, keys: _keys);
      return;
    }
    if (commandId == 'workbench.toggleBottomNav') {
      _bottomNavCollapsed.value = !_bottomNavCollapsed.value;
      return;
    }
    if (commandId == 'lsp.stop') {
      await _app.stopLanguageServers();
      if (mounted) setState(() {});
      return;
    }
    if (commandId == 'editor.nextProblem' || commandId == 'editor.prevProblem') {
      _stepProblem(forward: commandId == 'editor.nextProblem');
      return;
    }
    if (commandId == 'editor.goToDefinition') {
      await _lspGoToDefinition();
      return;
    }
    if (commandId == 'editor.showHover') {
      await _lspShowHover();
      return;
    }
    if (commandId == 'editor.undo') {
      final tab = _state.editor.activeGroup.activeTab;
      final c = tab == null
          ? null
          : _app.editorSession.controllerFor(tab.path);
      if (c != null && c.undo()) setState(() {});
      return;
    }
    if (commandId == 'editor.redo') {
      final tab = _state.editor.activeGroup.activeTab;
      final c = tab == null
          ? null
          : _app.editorSession.controllerFor(tab.path);
      if (c != null && c.redo()) setState(() {});
      return;
    }
    if (commandId == 'editor.closeTab') {
      final group = _state.editor.activeGroup;
      final tab = group.activeTab;
      if (tab == null) return;
      final dirty =
          _app.editorSession.isDirty(tab.path) || tab.isDirty;
      if (dirty) {
        final action = await UnsavedChangesDialog.show(
          context,
          fileName: tab.fileName,
        );
        if (action == null || action == UnsavedChangesAction.cancel) return;
        if (action == UnsavedChangesAction.save) {
          await _saveFile(tab.path);
          if (_app.editorSession.isDirty(tab.path)) return;
        }
      }
      final path = tab.path;
      _update((s) {
        final next = s.editor.closeActiveTab();
        _app.editorSession.closeIfUnused(path, next.isPathOpen(path));
        return s.copyWith(editor: next);
      });
      return;
    }

    final result = await _app.executor.execute(
      commandId,
      CommandContext(
        state: _state,
        updateState: _update,
        services: _app.services,
        args: args,
      ),
    );

    if (!mounted) return;
    switch (result.status) {
      case CommandResultStatus.unknown:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.unknownCommand(commandId))),
        );
      case CommandResultStatus.error:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.commandFailed(commandId, '${result.error}'),
            ),
          ),
        );
      case CommandResultStatus.disabled:
      case CommandResultStatus.ok:
        break;
    }
  }

  Future<void> _openFile(String path) async {
    try {
      await _app.openFile(path);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userFacingError(e, context.l10n))),
      );
    }
  }

  Future<void> _saveFile(String path) async {
    AppLog.breadcrumb('saveFile');
    final result = await _app.saveFile(path);
    if (!mounted) return;
    if (result.kind == SaveResultKind.conflict && result.conflict != null) {
      final resolution = await SaveConflictDialog.show(
        context,
        conflict: result.conflict!,
      );
      if (!mounted) return;
      switch (resolution) {
        case ConflictResolution.overwrite:
          await _app.saveFile(path, force: true);
        case ConflictResolution.reload:
          await _app.reloadFile(path);
          setState(() {});
        case ConflictResolution.keepLocal:
        case ConflictResolution.cancel:
        case null:
          break;
      }
    } else if (result.kind == SaveResultKind.error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.error ?? context.l10n.errorGeneric)),
      );
    } else {
      setState(() {});
    }
  }
}
