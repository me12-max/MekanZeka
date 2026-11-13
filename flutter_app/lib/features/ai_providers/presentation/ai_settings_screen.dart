// ============================================================
// flutter_app/lib/screens/ai_settings_screen.dart
// Haziran 2026 — Çoklu AI provider Ayarları
//
// Kullanıcı her provider için ayrı ayrı API key (Anthropic/OpenAI/
// Gemini) ya da host (Ollama) girip aktif eder. Birden fazla
// provider yapılandırılmışsa hangisinin kullanılacağı ("Aktif
// Model") kullanıcı tarafından seçilir — otomatik fallback yok.
// ============================================================

import 'package:flutter/material.dart';

import '../data/ai_provider_service.dart';
import '../data/ai_model.dart';
import '../../../core/app_error.dart';
import '../../../ui/design/aether_theme.dart';

import '../../../ui/widgets/aether_state_views.dart';
import '../../../l10n/app_localizations.dart';
// Colors resolve via AetherThemeTokens / brightness (light default).

part 'ai_settings_active_model.dart';
part 'ai_settings_provider_card.dart';
part 'ai_settings_provider_form.dart';

class AiSettingsScreen extends StatefulWidget {
  const AiSettingsScreen({super.key});
  @override
  State<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends State<AiSettingsScreen> {
  List<String> _enabledIds = [];
  String? _activeId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final ids = await AiProviderService.enabledProviderIds();
    final active = await AiProviderService.getActiveProviderId();
    if (!mounted) return;
    setState(() {
      _enabledIds = ids;
      _activeId = active;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {

    final t = AetherThemeTokens.of(context);
    return Scaffold(
      backgroundColor: t.canvas,
      appBar: AppBar(
        backgroundColor: t.chrome,
        foregroundColor: t.textPrimary,
        elevation: 0,
        title: Text(
          context.l10n.aiSettingsTitle,
          style: AetherTypography.uiSubtitle.copyWith(color: t.textPrimary),
        ),
      ),
      body: _loading
          ? const AetherLoadingView()
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (AiProviderService.lastRehydrateErrors.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (Theme.of(context).brightness == Brightness.light
                              ? AetherLightStatus.warning
                              : AetherStatus.warning)
                          .withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Theme.of(context).brightness == Brightness.light
                            ? AetherLightStatus.warning
                            : AetherStatus.warning,
                      ),
                    ),
                    child: Text(
                      context.l10n.aiProvidersPartialLoadFailed(AiProviderService.lastRehydrateErrors.take(3).join('\n')),
                      style: AetherTypography.uiCaption.copyWith(
                        color: t.textPrimary,
                      ),
                    ),
                  ),
                ],
                Text(
                  context.l10n.aiSettingsIntro,
                  style: AetherTypography.uiCaption.copyWith(
                    color: t.textSecondary,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                if (_enabledIds.length > 1) ...[
                  _ActiveModelSelector(
                    enabledIds: _enabledIds,
                    activeId: _activeId,
                    onChanged: _refresh,
                  ),
                  const SizedBox(height: 20),
                ],
                ...aiProviders.map((info) => Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _ProviderCard(
                        info: info,
                        isEnabled: _enabledIds.contains(info.id),
                        isActive: _activeId == info.id,
                        onChanged: _refresh,
                      ),
                    )),
              ],
            ),
    );
  }
}
