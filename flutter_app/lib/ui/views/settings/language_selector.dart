// ============================================================
// MekanZeka — Settings: language selector (English / Türkçe)
// ============================================================

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../design/mekan_theme.dart';

/// Ayarlar → Dil. Varsayılan English; seçim `WorkbenchLayoutState.locale`
/// içinde saklanır (bkz. settings_view.dart).
class LanguageSelector extends StatelessWidget {
  const LanguageSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  /// `en` | `tr`
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = MekanThemeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MekanSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.language,
            style: MekanTypography.uiBody.copyWith(color: t.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            context.l10n.languageSubtitle,
            style: MekanTypography.uiCaption.copyWith(color: t.textTertiary),
          ),
          const SizedBox(height: MekanSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              // Dil adları kendi dilinde yazılır; çevrilmez.
              segments: const [
                ButtonSegment(
                  value: 'en',
                  icon: Icon(Icons.language, size: 16),
                  label: Text('English'),
                ),
                ButtonSegment(
                  value: 'tr',
                  icon: Icon(Icons.language, size: 16),
                  label: Text('Türkçe'),
                ),
              ],
              selected: {value},
              onSelectionChanged: (s) {
                if (s.isEmpty) return;
                onChanged(s.first);
              },
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
