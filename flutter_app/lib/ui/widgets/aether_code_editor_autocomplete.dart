part of 'aether_code_editor.dart';

// ── Autocomplete overlay ──────────────────────────────────────────────────

class _AutocompleteOverlay extends StatelessWidget
    implements PreferredSizeWidget {
  const _AutocompleteOverlay({
    required this.notifier,
    required this.onSelected,
  });

  final ValueListenable<CodeAutocompleteEditingValue?> notifier;
  final ValueChanged<CodeAutocompleteResult> onSelected;

  @override
  Size get preferredSize => const Size(280, 200);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CodeAutocompleteEditingValue?>(
      valueListenable: notifier,
      builder: (context, value, _) {
        if (value == null || value.prompts.isEmpty) {
          return const SizedBox.shrink();
        }
        final tokens = AetherThemeTokens.of(context);
        return Material(
          elevation: 8,
          borderRadius: BorderRadius.circular(8),
          color: tokens.elevated,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200, maxWidth: 320),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 4),
              shrinkWrap: true,
              itemCount: value.prompts.length,
              itemBuilder: (context, index) {
                final prompt = value.prompts[index];
                final selected = index == value.index;
                return InkWell(
                  onTap: () => onSelected(CodeAutocompleteResult.fromWord(prompt.word)),
                  child: Container(
                    color: selected
                        ? AetherEditor.selection
                        : Colors.transparent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _iconFor(prompt),
                          size: 14,
                          color: tokens.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            prompt.word,
                            style: AetherTypography.code.copyWith(
                              fontSize: 13,
                              color: tokens.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (prompt is CodeFieldPrompt)
                          Text(
                            prompt.type,
                            style: TextStyle(
                              fontSize: 11,
                              color: tokens.textTertiary,
                            ),
                          ),
                        if (prompt is CodeFunctionPrompt)
                          Text(
                            prompt.type,
                            style: TextStyle(
                              fontSize: 11,
                              color: tokens.textTertiary,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  IconData _iconFor(CodePrompt prompt) {
    if (prompt is CodeFunctionPrompt) return Icons.functions;
    if (prompt is CodeFieldPrompt) return Icons.data_object;
    return Icons.key;
  }
}
