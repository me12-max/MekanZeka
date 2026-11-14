// ============================================================
// AetherOS — Login / SSO screen
//
// Google + GitHub + Guest. Theme tokens only (no raw hex Color literals).
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/design/aether_theme.dart';
import '../data/auth_service.dart';
import 'auth_providers.dart';

class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    final busy = auth.isBusy;
    final t = AetherThemeTokens.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: t.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  Icon(
                    Icons.auto_awesome,
                    size: 40,
                    color: t.accent,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'AetherOS',
                    textAlign: TextAlign.center,
                    style: AetherTypography.uiSubtitle.copyWith(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: t.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Denetlenebilir AI kodlama agent’ı',
                    textAlign: TextAlign.center,
                    style: AetherTypography.uiBody.copyWith(
                      color: t.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 40),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: t.panel,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: t.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Devam etmek için giriş yap',
                          style: AetherTypography.uiBody.copyWith(
                            fontWeight: FontWeight.w600,
                            color: t.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Hesabın yalnızca bu cihazda tutulur. Sunucu yok.',
                          style: AetherTypography.uiCaption.copyWith(
                            color: t.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _ProviderButton(
                          label: 'Google ile devam et',
                          icon: Icons.g_mobiledata_rounded,
                          enabled: !busy,
                          onPressed: () => ref
                              .read(authControllerProvider.notifier)
                              .signInWithGoogle(),
                        ),
                        const SizedBox(height: 10),
                        _ProviderButton(
                          label: AuthConfig.githubConfigured
                              ? 'GitHub ile devam et'
                              : 'GitHub (yapılandırılmadı)',
                          icon: Icons.code,
                          enabled: !busy && AuthConfig.githubConfigured,
                          onPressed: () => ref
                              .read(authControllerProvider.notifier)
                              .signInWithGitHub(),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(child: Divider(color: t.border)),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                'veya',
                                style: AetherTypography.uiCaption.copyWith(
                                  color: t.textSecondary,
                                ),
                              ),
                            ),
                            Expanded(child: Divider(color: t.border)),
                          ],
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => ref
                                  .read(authControllerProvider.notifier)
                                  .continueAsGuest(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: t.textPrimary,
                            side: BorderSide(color: t.border),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text('Misafir olarak devam et'),
                        ),
                      ],
                    ),
                  ),
                  if (auth.errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        auth.errorMessage!,
                        style: AetherTypography.uiCaption.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ),
                  ],
                  if (busy) ...[
                    const SizedBox(height: 24),
                    const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),
                  Text(
                    'Misafir modunda tüm özellikler çalışır; kimlik kaydedilmez.',
                    textAlign: TextAlign.center,
                    style: AetherTypography.uiCaption.copyWith(
                      color: t.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProviderButton extends StatelessWidget {
  const _ProviderButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon, size: 22),
      label: Text(label),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }
}
