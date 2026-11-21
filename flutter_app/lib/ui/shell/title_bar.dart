import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../design/mekan_theme.dart';
import 'responsive.dart';

/// Title bar: app name + workspace; on mobile, menu / command actions.
class MekanTitleBar extends StatelessWidget {
  const MekanTitleBar({
    super.key,
    required this.state,
    this.height = 36,
    this.onMenu,
    this.onCommandPalette,
    this.onQuickOpen,
  });

  final AppState state;
  final double height;
  final VoidCallback? onMenu;
  final VoidCallback? onCommandPalette;
  final VoidCallback? onQuickOpen;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    final name = state.workspace.rootName ?? 'MekanZeka';
    final width = MediaQuery.sizeOf(context).width;
    final mobile = layoutModeForWidth(width) == MekanLayoutMode.mobile;

    return Container(
      height: height,
      color: t.chrome,
      padding: const EdgeInsets.symmetric(horizontal: MekanSpacing.sm),
      child: Row(
        children: [
          if (mobile && onMenu != null) ...[
            IconButton(
              icon: const Icon(MekanIcons.menu, size: 18),
              color: t.textSecondary,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              tooltip: context.l10n.menu,
              onPressed: onMenu,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            context.l10n.appTitle,
            style: MekanTypography.uiLabel.copyWith(
              color: t.textSecondary,
            ),
          ),
          const SizedBox(width: MekanSpacing.sm),
          Text(
            '—',
            style: MekanTypography.uiLabel.copyWith(
              color: t.textTertiary,
            ),
          ),
          const SizedBox(width: MekanSpacing.sm),
          Expanded(
            child: Text(
              name,
              style: MekanTypography.uiLabel.copyWith(
                color: t.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (mobile) ...[
            if (onQuickOpen != null)
              IconButton(
                icon: const Icon(MekanIcons.file, size: 18),
                color: t.textSecondary,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                tooltip: context.l10n.quickOpen,
                onPressed: onQuickOpen,
              ),
            if (onCommandPalette != null)
              IconButton(
                icon: const Icon(MekanIcons.search, size: 18),
                color: t.textSecondary,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                tooltip: context.l10n.commandPalette,
                onPressed: onCommandPalette,
              ),
          ],
        ],
      ),
    );
  }
}
