// MekanZeka — Workbench Settings (Faz 5 / Operasyon)
// Operational chrome settings are separate from AI model/provider settings.

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../../../application/service_scope.dart';
import '../../../core/app_error.dart';
import '../../../editor/editor_capabilities.dart';
import '../../../features/ai_providers/presentation/ai_settings_screen.dart';
import '../../../features/github/presentation/github_settings_screen.dart';
import '../../../features/settings/presentation/backup_screen.dart';
import '../../../navigation/navigation_item.dart';
import '../../../src/rust/api/mekanzeka.dart' as rust;
import '../../../state/app_state.dart';
import '../../../state/editor_state.dart';
import '../../../state/workbench_state.dart';
import '../../design/mekan_theme.dart';
import 'language_selector.dart';
import '../../shell/responsive.dart';
import '../../../l10n/app_localizations.dart';

part 'settings_view_widgets.dart';

/// Workbench Settings — chrome toggles, editor prefs, operational links.
class SettingsView extends StatelessWidget {
  const SettingsView({
    super.key,
    required this.state,
    required this.onStateUpdate,
    this.onOpenLegacy,
    this.onOpenShortcuts,
  });

  final AppState state;
  final void Function(AppState Function(AppState)) onStateUpdate;
  final VoidCallback? onOpenLegacy;

  /// Verilirse "Klavye kısayolları" satırı gösterilir.
  final VoidCallback? onOpenShortcuts;

  WorkbenchLayoutState get _wb => state.workbench;
  EditorPreferences get _editorPrefs => state.editor.preferences;

  void _patch(WorkbenchLayoutState Function(WorkbenchLayoutState) fn) {
    onStateUpdate((s) => s.copyWith(workbench: fn(s.workbench)));
  }

  void _patchEditorPrefs(EditorPreferences Function(EditorPreferences) fn) {
    onStateUpdate((s) => s.copyWith(
          editor: s.editor.copyWith(preferences: fn(s.editor.preferences)),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    return ListView(
      padding: const EdgeInsets.all(MekanSpacing.md),
      children: [
        Text(
          context.l10n.settings,
          style: MekanTypography.uiSubtitle.copyWith(
            color: t.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: MekanSpacing.xs),
        Text(
          context.l10n.settingsIntro,
          style: MekanTypography.uiCaption.copyWith(color: t.textTertiary),
        ),
        const SizedBox(height: MekanSpacing.lg),

        // ── Runtime ──────────────────────────────────────────────────────
        _SectionHeader(label: context.l10n.sectionRuntime),
        const _RuntimeInfoCard(),
        const SizedBox(height: MekanSpacing.lg),

        // ── Operasyon: Workbench chrome ──────────────────────────────────
        _SectionHeader(label: context.l10n.sectionWorkbench),
        _ChromeSwitch(
          title: context.l10n.statusBar,
          value: _wb.statusBarVisible,
          onChanged: (v) => _patch((w) => w.copyWith(statusBarVisible: v)),
        ),
        _ChromeSwitch(
          title: context.l10n.bottomPanel,
          value: _wb.bottomPanelVisible,
          onChanged: (v) => _patch((w) => w.copyWith(bottomPanelVisible: v)),
        ),
        _ChromeSwitch(
          title: context.l10n.activityBar,
          value: _wb.activityBarVisible,
          onChanged: (v) => _patch((w) => w.copyWith(activityBarVisible: v)),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            context.l10n.density,
            style: MekanTypography.uiBody.copyWith(color: t.textPrimary),
          ),
          subtitle: Text(
            context.l10n.densitySubtitle,
            style: MekanTypography.uiCaption.copyWith(color: t.textTertiary),
          ),
          trailing: DropdownButton<String>(
            value: _wb.density,
            dropdownColor: t.popup,
            underline: const SizedBox.shrink(),
            style: MekanTypography.uiBody.copyWith(color: t.textPrimary),
            items: [
              DropdownMenuItem(value: 'compact', child: Text(context.l10n.densityCompact)),
              DropdownMenuItem(value: 'standard', child: Text(context.l10n.densityStandard)),
              DropdownMenuItem(value: 'comfortable', child: Text(context.l10n.densityComfortable)),
            ],
            onChanged: (v) {
              if (v != null) _patch((w) => w.copyWith(density: v));
            },
          ),
        ),
        const SizedBox(height: MekanSpacing.sm),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: MekanSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.theme,
                style: MekanTypography.uiBody.copyWith(color: t.textPrimary),
              ),
              const SizedBox(height: 2),
              Text(
                context.l10n.themeSubtitle,
                style:
                    MekanTypography.uiCaption.copyWith(color: t.textTertiary),
              ),
              const SizedBox(height: MekanSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: 'light',
                      icon: Icon(Icons.light_mode, size: 16),
                      label: Text(context.l10n.themeLight),
                    ),
                    ButtonSegment(
                      value: 'dark',
                      icon: Icon(Icons.dark_mode, size: 16),
                      label: Text(context.l10n.themeDark),
                    ),
                    ButtonSegment(
                      value: 'system',
                      icon: Icon(Icons.brightness_auto, size: 16),
                      label: Text(context.l10n.themeSystem),
                    ),
                  ],
                  selected: {_wb.themeMode},
                  onSelectionChanged: (s) {
                    if (s.isEmpty) return;
                    _patch((w) => w.copyWith(themeMode: s.first));
                  },
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ),
        ),

        LanguageSelector(
          value: _wb.effectiveLocale,
          onChanged: (v) => _patch((w) => w.copyWith(locale: v)),
        ),

        const SizedBox(height: MekanSpacing.lg),

        // ── Editor ───────────────────────────────────────────────────────
        Builder(builder: (context) {
          final caps = EditorCapabilities.resolve(
            formFactor: layoutModeOf(context).name,
          );
          final wrap = _editorPrefs.wordWrap ?? caps.wordWrapDefault;
          final lines =
              _editorPrefs.showLineNumbers ?? caps.showLineNumbersDefault;
          final fontSize =
              _editorPrefs.fontSize ?? EditorPreferences.defaultFontSize;
          final tabSize =
              _editorPrefs.tabSize ?? EditorPreferences.defaultTabSize;
          final minimap = _editorPrefs.showMinimap ?? false;
          final hasOverride = _editorPrefs.wordWrap != null ||
              _editorPrefs.showLineNumbers != null ||
              _editorPrefs.fontSize != null ||
              _editorPrefs.tabSize != null ||
              _editorPrefs.showMinimap != null;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SectionHeader(label: context.l10n.sectionEditor),
              _ChromeSwitch(
                title: context.l10n.wordWrap,
                subtitle: _editorPrefs.wordWrap == null
                    ? context.l10n.platformDefault
                    : null,
                value: wrap,
                onChanged: (v) =>
                    _patchEditorPrefs((p) => p.copyWith(wordWrap: v)),
              ),
              _ChromeSwitch(
                title: context.l10n.lineNumbers,
                subtitle: _editorPrefs.showLineNumbers == null
                    ? context.l10n.platformDefault
                    : null,
                value: lines,
                onChanged: (v) => _patchEditorPrefs(
                    (p) => p.copyWith(showLineNumbers: v)),
              ),
              _ChromeSwitch(
                title: context.l10n.minimap,
                subtitle: context.l10n.minimapSubtitle,
                value: minimap,
                onChanged: (v) =>
                    _patchEditorPrefs((p) => p.copyWith(showMinimap: v)),
              ),
              if (onOpenShortcuts != null)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.keyboard_outlined, color: t.textSecondary),
                  title: Text(
                    context.l10n.keyboardShortcuts,
                    style:
                        MekanTypography.uiBody.copyWith(color: t.textPrimary),
                  ),
                  subtitle: Text(
                    context.l10n.assignShortcutsHint,
                    style: MekanTypography.uiCaption
                        .copyWith(color: t.textTertiary),
                  ),
                  trailing: Icon(Icons.chevron_right, color: t.textTertiary),
                  onTap: onOpenShortcuts,
                ),
              if (defaultTargetPlatform == TargetPlatform.android)
                Padding(
                  padding: const EdgeInsets.only(bottom: MekanSpacing.sm),
                  child: Text(
                    context.l10n.gboardTip,
                    style: MekanTypography.uiCaption
                        .copyWith(color: t.textTertiary),
                  ),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.l10n.fontSize,
                  style: MekanTypography.uiBody.copyWith(color: t.textPrimary),
                ),
                subtitle: Text(
                  _editorPrefs.fontSize == null
                      ? context.l10n.fontSizeThemeDefault(fontSize.toStringAsFixed(1))
                      : fontSize.toStringAsFixed(1),
                  style:
                      MekanTypography.uiCaption.copyWith(color: t.textTertiary),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: context.l10n.decrease,
                      onPressed: fontSize <= EditorPreferences.minFontSize
                          ? null
                          : () => _patchEditorPrefs(
                                (p) => p.copyWith(fontSize: fontSize - 0.5),
                              ),
                      icon: Icon(Icons.remove, size: 18, color: t.textSecondary),
                    ),
                    Text(
                      fontSize.toStringAsFixed(1),
                      style: MekanTypography.uiBody.copyWith(
                        color: t.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    IconButton(
                      tooltip: context.l10n.increase,
                      onPressed: fontSize >= EditorPreferences.maxFontSize
                          ? null
                          : () => _patchEditorPrefs(
                                (p) => p.copyWith(fontSize: fontSize + 0.5),
                              ),
                      icon: Icon(Icons.add, size: 18, color: t.textSecondary),
                    ),
                  ],
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.l10n.tabSize,
                  style: MekanTypography.uiBody.copyWith(color: t.textPrimary),
                ),
                subtitle: Text(
                  context.l10n.tabSizeSubtitle,
                  style:
                      MekanTypography.uiCaption.copyWith(color: t.textTertiary),
                ),
                trailing: DropdownButton<int>(
                  value: tabSize,
                  dropdownColor: t.popup,
                  underline: const SizedBox.shrink(),
                  style: MekanTypography.uiBody.copyWith(color: t.textPrimary),
                  items: const [
                    DropdownMenuItem(value: 2, child: Text('2')),
                    DropdownMenuItem(value: 4, child: Text('4')),
                    DropdownMenuItem(value: 8, child: Text('8')),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      _patchEditorPrefs((p) => p.copyWith(tabSize: v));
                    }
                  },
                ),
              ),
              if (hasOverride)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => _patchEditorPrefs(
                      (_) => const EditorPreferences(),
                    ),
                    child: Text(
                      context.l10n.resetEditorDefaults,
                      style:
                          MekanTypography.uiCaption.copyWith(color: t.accent),
                    ),
                  ),
                ),
              const SizedBox(height: MekanSpacing.lg),
            ],
          );
        }),

        // ── AI / Model ───────────────────────────────────────────────────
        _SectionHeader(label: context.l10n.sectionAiModel),
        _LinkCard(
          icon: Icons.smart_toy_outlined,
          title: context.l10n.aiProviders,
          subtitle:
              context.l10n.aiProvidersSubtitle,
          footer:
              context.l10n.aiProvidersFooter,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AiSettingsScreen(),
              ),
            );
          },
        ),

        // ── GitHub ───────────────────────────────────────────────────────
        _SectionHeader(label: context.l10n.sectionGithub),
        _LinkCard(
          icon: Icons.cloud_sync_outlined,
          title: context.l10n.githubConnection,
          subtitle:
              context.l10n.githubConnectionSubtitle,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const GithubSettingsScreen(),
              ),
            );
          },
        ),

        // ── Denetim ──────────────────────────────────────────────────────
        _SectionHeader(label: context.l10n.sectionAudit),
        _LinkCard(
          icon: Icons.fact_check_outlined,
          title: context.l10n.auditLogs,
          subtitle: context.l10n.auditLogsSubtitle,
          onTap: () => onStateUpdate(
            (s) => s.copyWith(
              navigation: s.navigation.activate(BuiltInActivities.audit),
            ),
          ),
        ),

        // ── Operasyon: yedekleme ─────────────────────────────────────────
        _SectionHeader(label: context.l10n.sectionOperations),
        _LinkCard(
          icon: Icons.backup_outlined,
          title: context.l10n.backupRestore,
          subtitle:
              context.l10n.backupRestoreSubtitle,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const BackupScreen(),
              ),
            );
          },
        ),

        // ── Hâlâ planlanan ───────────────────────────────────────────────
        _SectionHeader(label: context.l10n.sectionPlanned),
        _PlannedSection(title: context.l10n.plannedWorkspace,
          items: [context.l10n.plannedExcludePatterns, context.l10n.plannedFileWatcher],
        ),
        _PlannedSection(title: context.l10n.plannedSecurity,
          items: [context.l10n.plannedDefaultApproval, context.l10n.plannedCapabilityLimits],
        ),

        if (onOpenLegacy != null) ...[
          const SizedBox(height: MekanSpacing.md),
          OutlinedButton(
            onPressed: onOpenLegacy,
            child: Text(context.l10n.legacySettings),
          ),
        ],
        const SizedBox(height: MekanSpacing.xl),
      ],
    );
  }
}
