import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/domain/auth_user.dart';
import '../../features/auth/presentation/auth_providers.dart';
import '../../l10n/app_localizations.dart';
import '../../navigation/navigation_item.dart';
import '../../state/app_state.dart';
import '../design/aether_theme.dart';
import '../localized_labels.dart';
import 'responsive.dart';

/// Activity bar — vertical icon rail (explorer, search, scm, …).
/// Surfaces and accents resolve from [AetherThemeTokens] so light/dark stay in sync.
class AetherActivityBar extends ConsumerWidget {
  const AetherActivityBar({
    super.key,
    required this.state,
    required this.onStateUpdate,
    this.width = 48,
  });

  final AppState state;
  final void Function(AppState Function(AppState)) onStateUpdate;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AetherThemeTokens.of(context);
    final items = state.navigation.items;
    final activeId = state.navigation.activeId;
    final auth = ref.watch(authControllerProvider);
    final user = auth.user;

    return Container(
      width: width,
      color: t.chrome,
      child: Column(
        children: [
          for (final item in items)
            _ActivityButton(
              item: item,
              // Agent ikinci panelde yaşar: vurgu, panelin açık olmasına bağlıdır.
              selected: item.id == BuiltInActivities.agent
                  ? state.workbench.secondarySidebarVisible
                  : item.id == activeId,
              onTap: () {
                if (item.id == BuiltInActivities.agent) {
                  onStateUpdate((s) => s.copyWith(
                        workbench: s.workbench.copyWith(
                          secondarySidebarVisible:
                              !s.workbench.secondarySidebarVisible,
                        ),
                      ));
                  return;
                }
                // Tablette dosya paneli açılınca agent kapanır (ikisi sığmaz).
                final tablet = layoutModeOf(context).isTablet;
                onStateUpdate((s) => s.copyWith(
                      navigation: s.navigation.activate(item.id),
                      workbench: s.workbench.copyWith(
                        primarySidebarVisible: true,
                        secondarySidebarVisible:
                            tablet ? false : s.workbench.secondarySidebarVisible,
                      ),
                    ));
              },
            ),
          const Spacer(),
          if (user != null)
            _AccountChip(
              user: user,
              selected: activeId == BuiltInActivities.settings,
              onTap: () {
                onStateUpdate((s) => s.copyWith(
                      navigation: s.navigation.copyWith(
                        activeId: BuiltInActivities.settings,
                      ),
                      workbench: s.workbench.copyWith(
                        primarySidebarVisible: true,
                      ),
                    ));
              },
            ),
          _ActivityButton(
            item: NavigationItem(
              id: BuiltInActivities.settings,
              title: context.l10n.settings,
              icon: AetherIcons.settings,
            ),
            selected: activeId == BuiltInActivities.settings,
            onTap: () {
              onStateUpdate((s) => s.copyWith(
                    navigation: s.navigation.copyWith(
                      activeId: BuiltInActivities.settings,
                    ),
                    workbench: s.workbench.copyWith(
                      primarySidebarVisible: true,
                    ),
                  ));
            },
          ),
        ],
      ),
    );
  }
}

class _AccountChip extends StatelessWidget {
  const _AccountChip({
    required this.user,
    required this.onTap,
    this.selected = false,
  });

  final AuthUser user;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final photo = user.photoUrl;
    final raw = user.label.trim();
    final letter = raw.isNotEmpty ? raw[0].toUpperCase() : '?';

    return Semantics(
      button: true,
      label: user.label,
      child: Tooltip(
        message: user.label,
        child: InkWell(
          onTap: onTap,
          hoverColor: t.hover.withOpacity(0.5),
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: selected
                ? BoxDecoration(
                    color: t.accentMuted,
                    border: Border(
                      left: BorderSide(color: t.accent, width: 2),
                    ),
                  )
                : null,
            child: photo != null && photo.isNotEmpty
                ? CircleAvatar(
                    radius: 12,
                    backgroundImage: NetworkImage(photo),
                    backgroundColor: t.chrome,
                  )
                : CircleAvatar(
                    radius: 12,
                    backgroundColor: t.accentMuted,
                    child: Text(
                      letter,
                      style: TextStyle(
                        color: t.accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _ActivityButton extends StatelessWidget {
  const _ActivityButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final NavigationItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final color = selected ? t.accent : t.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: localizedActivityTitle(item, context.l10n),
      child: Tooltip(
        message: localizedActivityTitle(item, context.l10n),
        child: InkWell(
          onTap: onTap,
          hoverColor: t.hover.withOpacity(0.5),
          focusColor: t.accent.withOpacity(0.12),
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: selected
                ? BoxDecoration(
                    color: t.accentMuted,
                    border: Border(
                      left: BorderSide(color: t.accent, width: 2),
                    ),
                  )
                : null,
            child: Icon(item.icon, size: AetherIcons.sizeLg, color: color),
          ),
        ),
      ),
    );
  }
}
