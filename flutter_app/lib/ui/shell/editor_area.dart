import 'dart:async';

import 'package:flutter/material.dart';

import '../../agent/agent_models.dart';
import '../../application/service_scope.dart';
import '../../application/services/line_diff.dart';
import '../../core/app_log.dart';
import '../../editor/editor_controller.dart';
import '../../editor/editor_session.dart';
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../../state/editor_state.dart';
import '../../state/problem_navigation.dart';
import '../../state/problems_state.dart';
import '../design/aether_theme.dart';
import '../overlays/unsaved_changes_dialog.dart';
import 'line_problems_dialog.dart';
import '../widgets/aether_code_editor.dart';
import '../widgets/problem_squiggles.dart';

/// Bir dosyanın sorunlarını satır işaretine çevirir (0 tabanlı satır).
/// Aynı satırda hata varsa hata, yoksa uyarı gösterilir; info/hint çizilmez.
Map<int, ProblemLineKind>? problemLinesFor(
  List<ProblemItem> items,
  String path,
) {
  Map<int, ProblemLineKind>? out;
  for (final p in items) {
    if (p.path != path || p.line == null || p.line! < 1) continue;
    final kind = switch (p.severity) {
      ProblemSeverity.error => ProblemLineKind.error,
      ProblemSeverity.warning => ProblemLineKind.warning,
      _ => null,
    };
    if (kind == null) continue;
    out ??= {};
    final i = p.line! - 1;
    if (out[i] != ProblemLineKind.error) out[i] = kind;
  }
  return out;
}

class AetherEditorArea extends StatelessWidget {
  const AetherEditorArea({
    super.key,
    required this.state,
    required this.onStateUpdate,
    required this.editorSession,
    this.onSave,
  });

  final AppState state;
  final void Function(AppState Function(AppState)) onStateUpdate;
  final EditorSession editorSession;
  final Future<void> Function(String path)? onSave;

  @override
  Widget build(BuildContext context) {
    final groups = state.editor.groups;
    if (groups.length <= 1) {
      return _EditorGroupView(
        group: state.editor.activeGroup,
        groupIndex: state.editor.activeGroupIndex,
        state: state,
        onStateUpdate: onStateUpdate,
        editorSession: editorSession,
        onSave: onSave,
      );
    }
    return Row(
      children: [
        for (var i = 0; i < groups.length; i++) ...[
          if (i > 0) Container(width: 1, color: AetherThemeTokens.of(context).chrome),
          Expanded(
            child: _EditorGroupView(
              group: groups[i],
              groupIndex: i,
              state: state,
              onStateUpdate: onStateUpdate,
              editorSession: editorSession,
              onSave: onSave,
            ),
          ),
        ],
      ],
    );
  }
}

class _EditorGroupView extends StatelessWidget {
  const _EditorGroupView({
    required this.group,
    required this.groupIndex,
    required this.state,
    required this.onStateUpdate,
    required this.editorSession,
    this.onSave,
  });

  final EditorGroupState group;
  final int groupIndex;
  final AppState state;
  final void Function(AppState Function(AppState)) onStateUpdate;
  final EditorSession editorSession;
  final Future<void> Function(String path)? onSave;

  @override
  Widget build(BuildContext context) {
    final tab = group.activeTab;
    final controller =
        tab == null ? null : editorSession.controllerFor(tab.path);

    return Column(
      children: [
        _TabStrip(
          group: group,
          groupIndex: groupIndex,
          activeGroupIndex: state.editor.activeGroupIndex,
          editorSession: editorSession,
          onSave: onSave,
          onSelect: (tabIndex) {
            onStateUpdate((s) {
              final g =
                  s.editor.groups[groupIndex].copyWith(activeTabIndex: tabIndex);
              final groups = [...s.editor.groups];
              groups[groupIndex] = g;
              return s.copyWith(
                editor: s.editor.copyWith(
                  groups: groups,
                  activeGroupIndex: groupIndex,
                ),
              );
            });
          },
          onClose: (tabIndex) async {
            final path = group.tabs[tabIndex].path;
            final dirty =
                editorSession.isDirty(path) || group.tabs[tabIndex].isDirty;
            if (dirty) {
              final action = await UnsavedChangesDialog.show(
                context,
                fileName: group.tabs[tabIndex].fileName,
              );
              if (action == null || action == UnsavedChangesAction.cancel) {
                return;
              }
              if (action == UnsavedChangesAction.save) {
                await onSave?.call(path);
                // If still dirty after save attempt, do not close.
                if (editorSession.isDirty(path)) return;
              }
            }
            onStateUpdate((s) {
              final next = s.editor.closeTab(groupIndex, tabIndex);
              editorSession.closeIfUnused(path, next.isPathOpen(path));
              return s.copyWith(editor: next);
            });
          },
        ),
        Expanded(
          child: controller == null
              ? Container(
                  color: AetherThemeTokens.of(context).editor,
                  alignment: Alignment.center,
                  child: Text(
                    context.l10n.openFileFromExplorer,
                    style: AetherTypography.uiBody.copyWith(
                      color: AetherThemeTokens.of(context).textTertiary,
                    ),
                  ),
                )
              : _EditorSurface(
                  key: ValueKey(controller.path),
                  controller: controller,
                  preferences: state.editor.preferences,
                  problemLines: problemLinesFor(
                    state.problems.items,
                    controller.path,
                  ),
                  problemSquiggles: problemSquigglesFor(
                    state.problems.items,
                    controller.path,
                    errorColor: Theme.of(context).brightness == Brightness.light
                        ? AetherLightStatus.danger
                        : AetherStatus.danger,
                    warningColor:
                        Theme.of(context).brightness == Brightness.light
                            ? AetherLightStatus.warning
                            : AetherStatus.warning,
                  ),
                  onProblemLineTap: (line) => showLineProblems(
                    context,
                    problemsAtLine(
                      state.problems.items,
                      path: controller.path,
                      line: line,
                    ),
                  ),
                  onSave: onSave,
                  onDirtyChanged: () {
                    // Rebuild tab strip dirty indicators.
                    onStateUpdate((s) => s);
                  },
                ),
        ),
      ],
    );
  }
}

class _TabStrip extends StatelessWidget {
  const _TabStrip({
    required this.group,
    required this.groupIndex,
    required this.activeGroupIndex,
    required this.editorSession,
    required this.onSelect,
    required this.onClose,
    this.onSave,
  });

  final EditorGroupState group;
  final int groupIndex;
  final int activeGroupIndex;
  final EditorSession editorSession;
  final ValueChanged<int> onSelect;
  final Future<void> Function(int tabIndex) onClose;
  final Future<void> Function(String path)? onSave;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final active = group.activeTab;
    // Telefonda Ctrl+S yok: aktif sekme değiştiyse görünür bir Kaydet düğmesi.
    final canSave = onSave != null &&
        active != null &&
        (editorSession.isDirty(active.path) || active.isDirty);
    return Container(
      height: 34,
      color: t.tab,
      child: Row(
        children: [
          Expanded(child: _tabList(context)),
          if (canSave)
            IconButton(
              tooltip: context.l10n.save,
              icon: Icon(Icons.save_outlined, size: 18, color: t.accent),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 34),
              onPressed: () => unawaited(onSave!(active.path)),
            ),
        ],
      ),
    );
  }

  Widget _tabList(BuildContext context) {
    return SizedBox.expand(
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: group.tabs.length,
        itemBuilder: (context, index) {
          final tab = group.tabs[index];
          final selected =
              index == group.activeTabIndex && groupIndex == activeGroupIndex;
          final dirty = editorSession.isDirty(tab.path) || tab.isDirty;
          return InkWell(
            onTap: () => onSelect(index),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              color: selected ? AetherThemeTokens.of(context).tabActive : null,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dirty)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: AetherThemeTokens.of(context).accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  Text(
                    tab.fileName,
                    style: AetherTypography.fileName.copyWith(
                      color: selected
                          ? AetherThemeTokens.of(context).textPrimary
                          : AetherThemeTokens.of(context).textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => onClose(index),
                    child: Icon(
                      AetherIcons.close,
                      size: 14,
                      color: AetherThemeTokens.of(context).textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}


/// Thin adapter that keeps the existing call-site API while delegating
/// all editing to the professional [AetherCodeEditor].
///
/// Agent bu dosyayı değiştirdiyse (değişiklik günlüğü, git GEREKMEZ) kenar
/// çubuğunda eklenen/değişen/silinen satırları işaretler. İşaretler yalnızca
/// editördeki metin agent'ın bıraktığı metinle BİREBİR aynıyken gösterilir;
/// kullanıcı düzenlediyse konumlar kayacağı için gösterilmez.
class _EditorSurface extends StatefulWidget {
  const _EditorSurface({
    super.key,
    required this.controller,
    this.preferences = const EditorPreferences(),
    this.problemLines,
    this.onProblemLineTap,
    this.problemSquiggles,
    this.onSave,
    this.onDirtyChanged,
  });

  final EditorController controller;
  final EditorPreferences preferences;
  final Map<int, ProblemLineKind>? problemLines;
  final ValueChanged<int>? onProblemLineTap;
  final Map<int, List<ProblemSquiggle>>? problemSquiggles;
  final Future<void> Function(String path)? onSave;
  final VoidCallback? onDirtyChanged;

  @override
  State<_EditorSurface> createState() => _EditorSurfaceState();
}

class _EditorSurfaceState extends State<_EditorSurface> {
  AgentChangeRecord? _record;
  Map<int, LineMark> _marks = const {};
  StreamSubscription<Object?>? _sub;
  Timer? _debounce;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final services = ServiceScope.maybeOf(context);
    if (services == null) return;
    _load();
    // Akış sık tetiklenir (token/adım); günlüğü seyrek oku.
    _sub = services.agent.changes.listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 500), _load);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final services = ServiceScope.maybeOf(context);
    if (services == null) return;
    try {
      final path = widget.controller.path;
      final records = await services.agent.changeRecords(path: path);
      AgentChangeRecord? rec;
      for (final r in records) {
        if (!r.reverted && r.hasTextDiff && r.after != null) {
          rec = r; // en yeni önce
          break;
        }
      }
      final marks = rec == null
          ? const <int, LineMark>{}
          : lineMarks(rec.before, rec.after);
      if (!mounted) return;
      if (rec?.seq == _record?.seq && marks.length == _marks.length) return;
      setState(() {
        _record = rec;
        _marks = marks;
      });
    } catch (e, st) {
      AppLog.fine('Değişiklik günlüğü okunamadı (işaretsiz devam)', e, st);
      // Günlük okunamadı: işaretsiz devam (editör etkilenmez).
    }
  }

  Map<int, DiffLineKind>? get _gutter {
    final rec = _record;
    if (rec == null || _marks.isEmpty) return null;
    if (widget.controller.document.content != rec.after) return null;
    return {
      for (final e in _marks.entries)
        e.key: switch (e.value) {
          LineMark.added => DiffLineKind.added,
          LineMark.modified => DiffLineKind.modified,
          LineMark.deleted => DiffLineKind.deleted,
        },
    };
  }

  @override
  Widget build(BuildContext context) {
    final prefs = widget.preferences;
    return AetherCodeEditor(
      controller: widget.controller,
      onSave: widget.onSave,
      onDirtyChanged: widget.onDirtyChanged,
      diffLines: _gutter,
      problemLines: widget.problemLines,
      onProblemLineTap: widget.onProblemLineTap,
      problemSquiggles: widget.problemSquiggles,
      // null → EditorCapabilities / theme defaults
      wordWrap: prefs.wordWrap,
      showLineNumbers: prefs.showLineNumbers,
      fontSize: prefs.fontSize,
    );
  }
}
