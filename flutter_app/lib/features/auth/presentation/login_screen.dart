// ============================================================
// AetherOS — Login / SSO screen
//
// Google + GitHub + Guest. Matches the neutral workbench aesthetic.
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final canvas = isDark
        ? AetherColorPrimitives.neutral0
        : AetherColorPrimitives.lightCanvas;
    final surface = isDark
        ? AetherColorPrimitives.neutral150
        : AetherColorPrimitives.lightPanel;
    final textPrimary = isDark
        ? AetherColorPrimitives.neutral950
        : AetherColorPrimitives.neutral100;
    final textSecondary = isDark
        ? AetherColorPrimitives.neutral800
        : AetherColorPrimitives.neutral600;
    final border = isDark
        ? AetherColorPrimitives.neutral300
        : const Color(0xFFD8DFEA);

    return Scaffold(
      backgroundColor: canvas,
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
                  // Mark
                  Icon(
                    Icons.auto_awesome,
                    size: 40,
                    color: isDark
                        ? AetherColorPrimitives.neutral900
                        : const Color(0xFF6B5CE7),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'AetherOS',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Denetlenebilir AI kodlama agent’ı',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 40),

                  // Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Devam etmek için giriş yap',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Hesabın yalnızca bu cihazda tutulur. Sunucu yok.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: textSecondary,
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
                            Expanded(child: Divider(color: border)),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                'veya',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textSecondary,
                                ),
                              ),
                            ),
                            Expanded(child: Divider(color: border)),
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
                            foregroundColor: textPrimary,
                            side: BorderSide(color: border),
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
                        color: isDark
                            ? const Color(0x33FF4D4F)
                            : const Color(0x14FF4D4F),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        auth.errorMessage!,
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark
                              ? const Color(0xFFFF8A8A)
                              : const Color(0xFFB42318),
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
                    style: TextStyle(
                      fontSize: 11.5,
                      color: textSecondary,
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
