part of 'script_editor_screen.dart';

class _TemplateBar extends StatelessWidget {
  final List<_Template> templates;
  final ValueChanged<_Template> onSelect;
  final VoidCallback onClear;

  const _TemplateBar({
    required this.templates,
    required this.onSelect,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) => Container(
    height: 40,
    color: AetherThemeTokens.of(context).canvas,
    child: Row(children: [
      Expanded(
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          children: templates.map((t) => InkWell(
            onTap: () => onSelect(t),
            child: Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: AetherThemeTokens.of(context).panel,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AetherAdaptive.wash),
              ),
              child: Center(child: Text(t.name,
                  style: const TextStyle(
                      color: AetherAdaptive.tertiary, fontSize: 11))),
            ),
          )).toList(),
        ),
      ),
      // Temizle
      InkWell(
        onTap: onClear,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Icon(Icons.delete_sweep,
              color: AetherAdaptive.tertiary, size: 18),
        ),
      ),
    ]),
  );
}

// ── Sprint 4 derleyici notu ───────────────────────────────

class _CompilerNotice extends StatelessWidget {
  final bool isWat;
  const _CompilerNotice({required this.isWat});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    color: AetherColorPrimitives.neutral100,
    child: Row(children: [
      Icon(
        isWat ? Icons.rocket_launch : Icons.info_outline,
        color: AetherAccent.primary,
        size: 14,
      ),
      const SizedBox(width: 8),
      Expanded(child: Text(
        isWat
            ? '▶ butonu: WAT → WASM derle + ModuleStore\'a yükle. '
              'Ardından WASM Modüller ekranından task gönder.'
            : 'JSON workflow kopyalayıp kaydet. '
              'Workflow çalıştırma ayrı aşamada gelecek.',
        style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 11),
      )),
    ]),
  );
}
