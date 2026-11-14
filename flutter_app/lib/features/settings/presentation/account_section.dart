// ============================================================
// AetherOS — Settings: account / session card
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/domain/auth_state.dart';
import '../../auth/domain/auth_user.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../../ui/design/aether_theme.dart';

/// Ayarlar ekranındaki hesap özeti + çıkış.
class AccountSection extends ConsumerWidget {
  const AccountSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final t = AetherThemeTokens.of(context);
    final user = auth.user;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AetherSpacing.sm),
          child: Text(
            'HESAP',
            style: AetherTypography.uiMicro.copyWith(
              color: t.textSecondary,
              letterSpacing: 0.7,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: AetherSpacing.md),
          padding: const EdgeInsets.all(AetherSpacing.md),
          decoration: BoxDecoration(
            color: t.panel,
            borderRadius: AetherRadius.cardR,
            border: Border.all(color: t.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _UserAvatar(user: user, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.label ?? 'Oturum yok',
                          style: AetherTypography.uiBody.copyWith(
                            color: t.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subtitleFor(auth),
                          style: AetherTypography.uiCaption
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
                                title: const Text('Çıkış yap'),
                                content: const Text(
                                  'Oturum kapatılacak. Yerel çalışma alanı silinmez.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: const Text('Vazgeç'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    child: const Text('Çıkış yap'),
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
                    label: const Text('Çıkış yap'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _subtitleFor(AuthState auth) {
    final user = auth.user;
    if (user == null) return 'Giriş yapılmadı';
    switch (user.provider) {
      case AuthProvider.google:
        return user.email ?? 'Google hesabı';
      case AuthProvider.github:
        return user.email ?? 'GitHub hesabı';
      case AuthProvider.guest:
        return 'Misafir modu — kimlik kaydedilmez';
    }
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar({required this.user, this.size = 32});

  final AuthUser? user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final photo = user?.photoUrl;
    if (photo != null && photo.isNotEmpty) {
      return CircleAvatar(
        radius: size / 2,
        backgroundImage: NetworkImage(photo),
        backgroundColor: t.chrome,
      );
    }
    final raw = user?.label.trim() ?? '';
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
