// ============================================================
// MekanZeka — Settings: account / session card
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_state.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../../l10n/app_localizations.dart';
import '../../../ui/design/mekan_theme.dart';

/// Ayarlar ekranındaki hesap özeti + çıkış.
class AccountSection extends ConsumerWidget {
  const AccountSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final t = MekanThemeTokens.of(context);
    final l = context.l10n;
    final user = auth.user;
    // Misafir adı depoda sabit bir dizge olarak durabilir; ekranda daima seçili dilde gösterilir.
    final label = user == null
        ? l.accountNoSession
        : (user.isGuest ? l.accountGuestName : user.label);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: MekanSpacing.sm),
          child: Text(
            l.accountSection,
            style: MekanTypography.uiMicro.copyWith(
              color: t.textSecondary,
              letterSpacing: 0.7,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: MekanSpacing.md),
          padding: const EdgeInsets.all(MekanSpacing.md),
          decoration: BoxDecoration(
            color: t.panel,
            borderRadius: MekanRadius.cardR,
            border: Border.all(color: t.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _UserAvatar(user: user, label: label, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: MekanTypography.uiBody.copyWith(
                            color: t.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subtitleFor(auth, l),
                          style: MekanTypography.uiCaption
                              .copyWith(color: t.textTertiary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (auth.isAuthenticated) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: auth.isBusy
                        ? null
                        : () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(l.accountSignOut),
                                content: Text(l.accountSignOutBody),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: Text(l.accountCancel),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    child: Text(l.accountSignOut),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await ref
                                  .read(authControllerProvider.notifier)
                                  .signOut();
                            }
                          },
                    icon: const Icon(Icons.logout, size: 18),
                    label: Text(l.accountSignOut),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _subtitleFor(AuthState auth, AppLocalizations l) {
    final user = auth.user;
    if (user == null) return l.accountNotSignedIn;
    switch (user.provider) {
      case AuthProvider.google:
        return user.email ?? l.accountGoogle;
      case AuthProvider.github:
        return user.email ?? l.accountGithub;
      case AuthProvider.guest:
        return l.accountGuestMode;
    }
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar({required this.user, required this.label, this.size = 32});

  final AuthUser? user;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    final photo = user?.photoUrl;
    if (photo != null && photo.isNotEmpty) {
      return CircleAvatar(
        radius: size / 2,
        backgroundImage: NetworkImage(photo),
        backgroundColor: t.chrome,
      );
    }
    final raw = user == null ? '' : label.trim();
    final letter = raw.isNotEmpty ? raw[0].toUpperCase() : '?';
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: t.accentMuted,
      child: Text(
        letter,
        style: TextStyle(
          color: t.accent,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.4,
        ),
      ),
    );
  }
}
