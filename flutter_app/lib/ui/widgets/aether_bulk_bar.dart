import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../state/selection.dart';
import '../design/aether_theme.dart';

/// Toplu işlem düğmesi. [enabled] false ise (seçimde uygun öğe yok) soluktur.
class BulkAction {
  const BulkAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.enabled = true,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final Future<void> Function() onPressed;
  final bool enabled;
  final bool destructive;
}

/// Seçim modunda altta çıkan eylem çubuğu: sayaç, tümünü seç, eylemler, kapat.
class AetherBulkBar extends StatelessWidget {
  const AetherBulkBar({
    super.key,
    required this.selection,
    required this.visibleIds,
    required this.actions,
  });

  final SelectionController selection;

  /// Şu an listede görünen kimlikler ("Tümünü seç" yalnızca bunları seçer).
  final List<String> visibleIds;
  final List<BulkAction> actions;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return ListenableBuilder(
      listenable: selection,
      builder: (context, _) {
        if (!selection.active) return const SizedBox.shrink();
        final allSelected = visibleIds.every(selection.contains);
        return Material(
          color: t.chrome,
          elevation: 8,
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 56,
              child: Row(
                children: [
                  IconButton(
                    tooltip: context.l10n.clearSelection,
                    icon: const Icon(Icons.close),
                    onPressed: selection.clear,
                  ),
                  Text(context.l10n.selectedCount(selection.count),
                      style: AetherTypography.uiBody
                          .copyWith(color: t.textPrimary)),
                  if (!allSelected)
                    TextButton(
                      onPressed: () => selection.selectAll(visibleIds),
                      child: Text(context.l10n.selectAll),
                    ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Row(
                        children: [
                          for (final a in actions)
                            TextButton.icon(
                              onPressed: a.enabled ? a.onPressed : null,
                              icon: Icon(a.icon, size: 18),
                              label: Text(a.label),
                              style: a.destructive
                                  ? TextButton.styleFrom(
                                      foregroundColor: AetherStatus.danger)
                                  : null,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Kartı seçilebilir yapar: uzun basma seçimi başlatır; seçim modundayken
/// dokunma seçimi değiştirir ve kartın kendi dokunma eylemi devre dışı kalır.
class AetherSelectable extends StatelessWidget {
  const AetherSelectable({
    super.key,
    required this.id,
    required this.selection,
    required this.child,
  });

  final String id;
  final SelectionController selection;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return ListenableBuilder(
      listenable: selection,
      builder: (context, _) {
        final mode = selection.active;
        final sel = selection.contains(id);
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onLongPress: () => selection.toggle(id),
          onTap: mode ? () => selection.toggle(id) : null,
          child: Stack(
            children: [
              AbsorbPointer(absorbing: mode, child: child),
              if (sel)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: t.accent, width: 2),
                      ),
                    ),
                  ),
                ),
              if (mode)
                Positioned(
                  top: 6,
                  right: 6,
                  child: IgnorePointer(
                    child: Icon(
                      sel ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 22,
                      color: sel ? t.accent : t.textTertiary,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Toplu işlem onayı. Kullanıcı onaylarsa `true`.
Future<bool> confirmBulk(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.dialogDismiss)),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: AetherStatus.danger)
              : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}
