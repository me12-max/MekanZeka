import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/app_log.dart';
import '../../core/app_error.dart';
import '../../l10n/app_localizations.dart';
import 'package:flutter/services.dart';

import '../../agent/fix_prompt.dart';
import '../../application/application.dart';
import '../../application/application_lsp.dart';
import '../../commands/command_context.dart';
import '../../commands/command_executor.dart';
import '../../commands/keymap.dart';
import '../../commands/keymap_controller.dart';
import 'keymap_activators.dart';
import '../../state/app_state.dart';
import '../../state/problem_navigation.dart';
import '../../state/problems_state.dart';
import '../../state/workbench_state.dart';
import '../design/aether_theme.dart';
import '../overlays/command_palette.dart';
import '../overlays/keybindings_view.dart';
import '../overlays/lsp_start_dialog.dart';
import '../overlays/quick_open.dart';
import '../overlays/save_conflict_dialog.dart';
import '../overlays/unsaved_changes_dialog.dart';
import 'activity_bar.dart';
import '../../application/services/workspace_service.dart'
    show WorkspaceChangeKind;
import 'app_state_selector.dart';
import 'bottom_panel.dart';
import 'editor_area.dart';
import 'mobile_nav.dart';
import 'editor_accessory_host.dart';
import 'mobile_nav_handle.dart';
import 'primary_sidebar.dart';
import 'problems_list.dart';
import 'resize.dart';
import 'secondary_sidebar.dart';
import 'status_bar.dart';
import 'responsive.dart';
import 'accessibility_scope.dart';
import 'title_bar.dart';
import '../../navigation/navigation_item.dart';

part 'aether_workbench_shortcuts.dart';
part 'aether_workbench_actions.dart';

enum _OverlayKind { none, commandPalette, quickOpen }

class AetherWorkbench extends StatefulWidget {
  const AetherWorkbench({super.key, required this.app});

  final AetherApplication app;

  @override
  State<AetherWorkbench> createState() => _AetherWorkbenchState();
}

class _AetherWorkbenchState extends State<AetherWorkbench>
    with _WorkbenchActions {
  late WorkbenchLayoutState _layout;

  /// Her zaman güncel durum (çağrı anında okunur).
  @override
  AppState get _state => widget.app.state;
  _OverlayKind _overlayField = _OverlayKind.none;
  @override
  _OverlayKind get _overlay => _overlayField;
  @override
  set _overlay(_OverlayKind value) => _overlayField = value;

  /// Aynı anda tek diyalog: art arda gelen izleyici olayları üst üste yığmasın.
  bool _externalDialogOpenField = false;
  @override
  bool get _externalDialogOpen => _externalDialogOpenField;
  @override
  set _externalDialogOpen(bool value) => _externalDialogOpenField = value;

  /// Mobil alt menünün elle gizlenmesi (tutamaç / komut). Oturumluk.
  @override
  final ValueNotifier<bool> _bottomNavCollapsed = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _layout = widget.app.state.workbench;
    widget.app.addListener(_onAppState);
    widget.app.addWatchListener(_onWatchEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_offerLanguageServers());
    });
  }

  @override
  void dispose() {
    _bottomNavCollapsed.dispose();
    widget.app.removeWatchListener(_onWatchEvent);
    widget.app.removeListener(_onAppState);
    super.dispose();
  }

  /// Shell yalnızca düzen bayraklarını (workbench) doğrudan kullanır; diğer
  /// dilimler [AppStateSelector] ile kendi bölgelerini günceller. Böylece
  /// terminal çıktısı / agent poll'u tüm kabuğu yeniden çizmez.
  void _onAppState(AppState s) {
    if (!mounted || identical(s.workbench, _layout)) return;
    setState(() => _layout = s.workbench);
  }

  @override
  Widget _sel<T>(
    T Function(AppState) selector,
    Widget Function(AppState) build, {
    bool watchRevision = false,
  }) =>
      AppStateSelector<T>(
        app: widget.app,
        selector: selector,
        watchRevision: watchRevision,
        builder: (_, s) => build(s),
      );

  @override
  void _update(AppState Function(AppState) updater) {
    widget.app.updateState(updater);
  }

  @override
  CommandContext get _ctx => CommandContext(
        state: _state,
        updateState: _update,
        services: widget.app.services,
      );

  void _onResize(ResizeRegion region, double delta) {
    _update((s) {
      final wb = s.workbench;
      switch (region) {
        case ResizeRegion.primarySidebar:
          return s.copyWith(
            workbench: wb.copyWith(
              primarySidebarWidth: (wb.primarySidebarWidth + delta).clamp(
                WorkbenchLayoutState.sidebarMin,
                WorkbenchLayoutState.sidebarMax,
              ),
            ),
          );
        case ResizeRegion.secondarySidebar:
          return s.copyWith(
            workbench: wb.copyWith(
              secondarySidebarWidth: (wb.secondarySidebarWidth - delta).clamp(
                WorkbenchLayoutState.sidebarMin,
                WorkbenchLayoutState.sidebarMax,
              ),
            ),
          );
        case ResizeRegion.bottomPanel:
          return s.copyWith(
            workbench: wb.copyWith(
              bottomPanelHeight: (wb.bottomPanelHeight - delta).clamp(
                WorkbenchLayoutState.panelMin,
                WorkbenchLayoutState.panelMax,
              ),
            ),
          );
      }
    });
  }

  void _mobileSelectActivity(String id) {
    _update((s) {
      final already =
          s.navigation.activeId == id && s.workbench.primarySidebarVisible;
      // Settings is not in navigation.items — set activeId directly.
      final nav = id == BuiltInActivities.settings
          ? s.navigation.copyWith(activeId: id)
          : s.navigation.activate(id);
      return s.copyWith(
        navigation: nav,
        workbench: s.workbench.copyWith(
          primarySidebarVisible: !already,
          secondarySidebarVisible: false,
        ),
      );
    });
  }

  /// Agent panelini (varsa mevcut yerleşimi bozmadan) açar.
  @override
  void _showAgentPanel() {
    final mode = layoutModeForWidth(MediaQuery.sizeOf(context).width);
    final narrow = mode == AetherLayoutMode.mobile || mode.isTablet;
    _update((s) => s.copyWith(
          navigation: s.navigation.activate(BuiltInActivities.agent),
          workbench: s.workbench.copyWith(
            secondarySidebarVisible: true,
            primarySidebarVisible:
                narrow ? false : s.workbench.primarySidebarVisible,
          ),
        ));
  }

  /// Masaüstü: alt paneli açıp Problems sekmesine geçer.
  @override
  void _showProblemsPanel() {
    _update((s) => s.copyWith(
          workbench: s.workbench.copyWith(bottomPanelVisible: true),
          panel: s.panel.activate('problems'),
        ));
  }

  void _mobileOpenAgent() {
    _update((s) => s.copyWith(
          navigation: s.navigation.activate(BuiltInActivities.agent),
          workbench: s.workbench.copyWith(
            secondarySidebarVisible: !s.workbench.secondarySidebarVisible,
            primarySidebarVisible: false,
          ),
        ));
  }

  void _closeMobileDrawer() {
    _update((s) => s.copyWith(
          workbench: s.workbench.copyWith(
            primarySidebarVisible: false,
            secondarySidebarVisible: false,
          ),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final wb = _state.workbench;
    final width = MediaQuery.sizeOf(context).width;
    final mode = layoutModeForWidth(width);
    final a11y = AccessibilityScope.of(context);
    final isMobile = mode == AetherLayoutMode.mobile;

    final showActivity = wb.activityBarVisible && mode.showActivityBar;
    final sidebars = effectiveSidebars(
      mode,
      primaryVisible: wb.primarySidebarVisible,
      secondaryVisible: wb.secondarySidebarVisible,
    );
    final showPrimary = sidebars.primary;
    final showSecondary = sidebars.secondary;
    final showPanel = wb.bottomPanelVisible && !isMobile;
    final showStatus = wb.statusBarVisible && !isMobile;
    // Mobile: drawer overlays instead of permanent sidebars.
    final showMobilePrimaryDrawer =
        isMobile && wb.primarySidebarVisible;
    final showMobileAgentDrawer =
        isMobile && wb.secondarySidebarVisible;
    a11y;

    return CallbackShortcuts(
      bindings: _shortcutBindings(),
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    _sel(
                      (s) => s.workspace,
                      (s) => AetherTitleBar(
                        state: s,
                        onMenu: isMobile
                            ? () => _mobileSelectActivity(
                                  _state.navigation.activeId,
                                )
                            : null,
                        onCommandPalette: isMobile
                            ? () => unawaited(_run('workbench.commandPalette'))
                            : null,
                        onQuickOpen: isMobile
                            ? () => unawaited(_run('workbench.quickOpen'))
                            : null,
                      ),
                    ),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showActivity)
                            _sel(
                              (s) => s.navigation,
                              (s) => AetherActivityBar(
                                state: s,
                                onStateUpdate: _update,
                              ),
                            ),
                          if (showPrimary) ...[
                            _sel(
                              (s) => (
                                s.workbench,
                                s.navigation,
                                s.workspace,
                                s.git
                              ),
                              (s) => AetherPrimarySidebar(
                                state: s,
                                onStateUpdate: _update,
                                onOpenFile: _openFile,
                                workspace: widget.app.services.workspace,
                                git: widget.app.services.git,
                                audit: widget.app.services.audit,
                                onToggleFolder: widget.app.toggleFolder,
                                onOpenShortcuts: () =>
                                    unawaited(_run('workbench.keyboardShortcuts')),
                              ),
                            ),
                            ResizeHandle(
                              axis: Axis.horizontal,
                              region: ResizeRegion.primarySidebar,
                              onResize: _onResize,
                            ),
                          ],
                          Expanded(
                            child: Column(
                              children: [
                                Expanded(
                                  child: _editorArea(),
                                ),
                                if (showPanel) ...[
                                  ResizeHandle(
                                    axis: Axis.vertical,
                                    region: ResizeRegion.bottomPanel,
                                    onResize: _onResize,
                                  ),
                                  _sel(
                                    (s) => (
                                      s.workbench,
                                      s.panel,
                                      s.problems,
                                      s.terminal
                                    ),
                                    (s) => AetherBottomPanel(
                                      state: s,
                                      onStateUpdate: _update,
                                      terminal: widget.app.services.terminal,
                                      onOpenProblem: _openProblem,
                                      onFixProblem: _fixWithAgent,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (showSecondary) ...[
                            ResizeHandle(
                              axis: Axis.horizontal,
                              region: ResizeRegion.secondarySidebar,
                              onResize: _onResize,
                            ),
                            _sel(
                              (s) => (s.workbench, s.agent),
                              (s) => AetherSecondarySidebar(
                                state: s,
                                onStateUpdate: _update,
                                agentService: widget.app.services.agent,
                                maxWidth: mode.isTablet
                                    ? width * kTabletSecondaryMaxFraction
                                    : null,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (showStatus)
                      _sel(
                        (s) => (s.git, s.problems, s.workbench, _app.lspActive),
                        (s) => AetherStatusBar(
                          state: s,
                          lspActive: _app.lspActive,
                          onProblemsTap: _showProblemsPanel,
                        ),
                      ),
                    if (isMobile)
                      AetherMobileBottomBars(
                        collapsed: _bottomNavCollapsed,
                        problemsBar: _sel(
                          (s) => s.problems,
                          (s) => AetherProblemsBar(
                            problems: s.problems,
                            onTap: _showMobileProblems,
                          ),
                        ),
                        nav: _sel(
                          (s) => (s.navigation, s.workbench),
                          (s) => AetherMobileBottomNav(
                            state: s,
                            onSelect: _mobileSelectActivity,
                            onOpenAgent: _mobileOpenAgent,
                          ),
                        ),
                      ),
                  ],
                ),
                // Mobile primary drawer (Explorer / Search / SCM / …)
                if (showMobilePrimaryDrawer)
                  Positioned.fill(
                    child: Row(
                      children: [
                        Expanded(
                          child: Material(
                            elevation: 8,
                            color: AetherThemeTokens.of(context).sidebar,
                            child: SafeArea(
                              child: Column(
                                children: [
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: IconButton(
                                      icon: const Icon(Icons.close, size: 20),
                                      color: AetherThemeTokens.of(context)
                                          .textSecondary,
                                      onPressed: _closeMobileDrawer,
                                    ),
                                  ),
                                  Expanded(
                                    child: _sel(
                                      (s) => (
                                        s.workbench,
                                        s.navigation,
                                        s.workspace,
                                        s.git
                                      ),
                                      (s) => AetherPrimarySidebar(
                                        state: s,
                                        onStateUpdate: _update,
                                        onOpenFile: (path) async {
                                          await _openFile(path);
                                          _closeMobileDrawer();
                                        },
                                        workspace:
                                            widget.app.services.workspace,
                                        git: widget.app.services.git,
                                        audit: widget.app.services.audit,
                                        onToggleFolder:
                                            widget.app.toggleFolder,
                                        onOpenShortcuts: () => unawaited(
                                            _run('workbench.keyboardShortcuts')),
                                        expand: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: _closeMobileDrawer,
                          child: Container(
                            width: width * 0.2,
                            color: AetherThemeTokens.of(context).overlay,
                          ),
                        ),
                      ],
                    ),
                  ),
                // Mobile agent drawer
                if (showMobileAgentDrawer)
                  Positioned.fill(
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: _closeMobileDrawer,
                          child: Container(
                            width: width * 0.2,
                            color: AetherThemeTokens.of(context).overlay,
                          ),
                        ),
                        Expanded(
                          child: Material(
                            elevation: 8,
                            color: AetherThemeTokens.of(context).sidebar,
                            child: SafeArea(
                              child: Column(
                                children: [
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: IconButton(
                                      icon: const Icon(Icons.close, size: 20),
                                      color: AetherThemeTokens.of(context)
                                          .textSecondary,
                                      onPressed: _closeMobileDrawer,
                                    ),
                                  ),
                                  Expanded(
                                    child: _sel(
                                      (s) => (s.workbench, s.agent),
                                      (s) => AetherSecondarySidebar(
                                        state: s,
                                        onStateUpdate: _update,
                                        agentService:
                                            widget.app.services.agent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_overlay == _OverlayKind.commandPalette)
                  CommandPalette(
                    registry: widget.app.registry,
                    executor: widget.app.executor,
                    context: _ctx,
                    keys: _keys,
                    onClose: () =>
                        setState(() => _overlay = _OverlayKind.none),
                    onExecute: _run,
                  ),
                if (_overlay == _OverlayKind.quickOpen)
                  QuickOpen(
                    workspace: widget.app.services.workspace,
                    onOpen: _openFile,
                    onClose: () =>
                        setState(() => _overlay = _OverlayKind.none),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
