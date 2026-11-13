part of 'ai_settings_screen.dart';

/// Provider yapılandırma formu — kart gövdesinden ayrılmış UI parçası.
///
/// State (controllers, flags) kartta kalır; form yalnızca sunum + callback alır.
class _ProviderForm extends StatelessWidget {
  const _ProviderForm({
    required this.info,
    required this.keyCtrl,
    required this.baseUrlCtrl,
    required this.modelCtrl,
    required this.model,
    required this.modelOptions,
    required this.hasStoredKey,
    required this.obscure,
    required this.saving,
    required this.testing,
    required this.fetchingModels,
    required this.isEnabled,
    required this.testOk,
    required this.testMsg,
    required this.onToggleObscure,
    required this.onModelChanged,
    required this.onFetchCloudModels,
    required this.onFetchOllamaModels,
    required this.onSave,
    required this.onTest,
    required this.onRemove,
  });

  final AiProviderInfo info;
  final TextEditingController keyCtrl;
  final TextEditingController baseUrlCtrl;
  final TextEditingController modelCtrl;
  final String model;
  final List<AiModelOption> modelOptions;
  final bool hasStoredKey;
  final bool obscure;
  final bool saving;
  final bool testing;
  final bool fetchingModels;
  final bool isEnabled;
  final bool? testOk;
  final String testMsg;

  final VoidCallback onToggleObscure;
  final ValueChanged<String> onModelChanged;
  final VoidCallback onFetchCloudModels;
  final VoidCallback onFetchOllamaModels;
  final VoidCallback onSave;
  final VoidCallback onTest;
  final VoidCallback onRemove;

  Color _statusColor(BuildContext context, {required bool ok}) {
    final light = Theme.of(context).brightness == Brightness.light;
    if (ok) {
      return light ? AetherLightStatus.success : AetherStatus.success;
    }
    return light ? AetherLightStatus.danger : AetherStatus.danger;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AetherThemeTokens.of(context);
    final l10n = context.l10n;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(color: tokens.border, height: 1),
        const SizedBox(height: 14),

        // ── Yardım kartı ─────────────────────────────────
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: tokens.textPrimary.withOpacity(0.04),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            info.helpText,
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 11.5,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // ── API key (cloud) ──────────────────────────────
        if (info.needsApiKey) ...[
          _label(context, l10n.apiKey),
          const SizedBox(height: 6),
          TextField(
            controller: keyCtrl,
            obscureText: obscure,
            style: TextStyle(
              color: tokens.textPrimary,
              fontFamily: 'monospace',
              fontSize: 13,
            ),
            decoration: _inputDecoration(
              context,
              hint: hasStoredKey ? l10n.apiKeyStored : 'sk-... / AIza...',
              suffixIcon: IconButton(
                icon: Icon(
                  obscure ? Icons.visibility_off : Icons.visibility,
                  color: tokens.textTertiary,
                  size: 18,
                ),
                onPressed: onToggleObscure,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],

        // ── Host (Ollama) ────────────────────────────────
        if (info.needsBaseUrl) ...[
          _label(context, l10n.serverAddress),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: TextField(
                controller: baseUrlCtrl,
                style: TextStyle(color: tokens.textPrimary, fontSize: 13),
                decoration: _inputDecoration(
                  context,
                  hint: 'http://127.0.0.1:11434',
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: l10n.listModels,
              onPressed: fetchingModels ? null : onFetchOllamaModels,
              icon: fetchingModels
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.accent,
                      ),
                    )
                  : Icon(Icons.sync, color: tokens.accent, size: 20),
            ),
          ]),
          const SizedBox(height: 16),
        ],

        // ── Model seçimi ─────────────────────────────────
        Row(
          children: [
            Expanded(child: _label(context, l10n.model)),
            if (info.needsApiKey)
              TextButton.icon(
                onPressed: fetchingModels ? null : onFetchCloudModels,
                style: TextButton.styleFrom(
                  foregroundColor: tokens.accent,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: fetchingModels
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tokens.accent,
                        ),
                      )
                    : const Icon(Icons.sync, size: 15),
                label: Text(
                  fetchingModels ? l10n.fetchingModels : l10n.fetchModels,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (modelOptions.isEmpty)
          TextField(
            controller: modelCtrl,
            style: TextStyle(color: tokens.textPrimary, fontSize: 13),
            decoration: _inputDecoration(
              context,
              hint: info.needsApiKey ? l10n.modelIdOptional : info.defaultModel,
            ),
            onChanged: onModelChanged,
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: tokens.canvas,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: modelOptions.any((m) => m.value == model)
                    ? model
                    : modelOptions.first.value,
                dropdownColor: tokens.panel,
                isExpanded: true,
                style: TextStyle(color: tokens.textPrimary, fontSize: 13),
                items: [
                  for (final m in modelOptions)
                    DropdownMenuItem(
                      value: m.value,
                      child: Text(m.label),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) onModelChanged(v);
                },
              ),
            ),
          ),
        const SizedBox(height: 18),

        // ── Aksiyon butonları ────────────────────────────
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: tokens.accent,
                foregroundColor: tokens.onAccent,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: saving ? null : onSave,
              icon: saving
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.onAccent,
                      ),
                    )
                  : const Icon(Icons.save, size: 15),
              label: Text(saving ? l10n.saving : l10n.save),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.accent,
                side: BorderSide(color: tokens.accent),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: (isEnabled && !testing) ? onTest : null,
              icon: testing
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: tokens.accent,
                      ),
                    )
                  : const Icon(Icons.wifi_tethering, size: 15),
              label: Text(l10n.test),
            ),
          ),
        ]),

        if (isEnabled) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: onRemove,
              style: TextButton.styleFrom(
                foregroundColor: _statusColor(context, ok: false),
              ),
              icon: const Icon(Icons.delete_outline, size: 16),
              label: Text(l10n.remove),
            ),
          ),
        ],

        if (testOk != null) ...[
          const SizedBox(height: 12),
          Builder(builder: (context) {
            final c = _statusColor(context, ok: testOk!);
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.withOpacity(0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    testOk!
                        ? '✅ ${l10n.connectionOk}!'
                        : '❌ ${l10n.connectionFailed}',
                    style: TextStyle(
                      color: c,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  if (testMsg.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      testMsg,
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _label(BuildContext context, String t) {
    return Text(
      t,
      style: TextStyle(
        color: AetherThemeTokens.of(context).textSecondary,
        fontSize: 12,
        letterSpacing: 0.8,
      ),
    );
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String hint,
    Widget? suffixIcon,
  }) {
    final tokens = AetherThemeTokens.of(context);
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: tokens.textTertiary),
      filled: true,
      fillColor: tokens.canvas,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: tokens.accent),
      ),
      suffixIcon: suffixIcon,
    );
  }
}
