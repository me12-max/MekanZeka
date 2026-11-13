import 'package:flutter/material.dart';

import '../../../features/remote/presentation/remote_screen.dart';
import '../../../features/tasks/presentation/log_screen.dart';
import '../../../features/tasks/presentation/submit_task_screen.dart';
import '../../../features/tasks/presentation/task_list_screen.dart';
import '../../../features/wasm/presentation/script_editor_screen.dart';
import '../../../features/wasm/presentation/wasm_module_screen.dart';
import '../../../features/workflows/presentation/workflow_screen.dart';
import '../../design/aether_theme.dart';
import '../../../l10n/app_localizations.dart';

enum _RunTab { tasks, submit, workflows, logs, wasm, script, remote }

/// Run / tasks hub embedded in the Workbench primary sidebar.
///
/// Screens are shown inline (no full-route push) so the workbench chrome
/// stays visible. Each tab still uses [ServiceScope] domain services.
class RunDebugView extends StatefulWidget {
  const RunDebugView({super.key});

  @override
  State<RunDebugView> createState() => _RunDebugViewState();
}

class _RunDebugViewState extends State<RunDebugView> {
  _RunTab _tab = _RunTab.tasks;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            AetherSpacing.sm,
            AetherSpacing.sm,
            AetherSpacing.sm,
            0,
          ),
          child: Row(
            children: [
              for (final tab in _RunTab.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(_label(context, tab)),
                    selected: _tab == tab,
                    onSelected: (_) => setState(() => _tab = tab),
                    selectedColor: t.accentMuted,
                    labelStyle: AetherTypography.uiMicro.copyWith(
                      color: _tab == tab ? t.accent : t.textSecondary,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: _body()),
      ],
    );
  }

  String _label(BuildContext context, _RunTab tab) => switch (tab) {
        _RunTab.tasks => context.l10n.tasksTitle,
        _RunTab.submit => context.l10n.submit,
        _RunTab.workflows => context.l10n.workflowTitle,
        _RunTab.logs => context.l10n.logsTitle,
        _RunTab.wasm => 'WASM',
        _RunTab.script => 'Script',
        _RunTab.remote => context.l10n.remoteTitle,
      };

  Widget _body() => switch (_tab) {
        _RunTab.tasks => const TaskListScreen(embedded: true),
        _RunTab.submit => const SubmitTaskScreen(embedded: true),
        _RunTab.workflows => const WorkflowScreen(embedded: true),
        _RunTab.logs => const LogScreen(embedded: true),
        _RunTab.wasm => const WasmModuleScreen(embedded: true),
        _RunTab.script => const ScriptEditorScreen(embedded: true),
        _RunTab.remote => const RemoteScreen(embedded: true),
      };
}
