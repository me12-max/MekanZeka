part of 'wasm_module_screen.dart';

class _ModuleCard extends StatelessWidget {
  final WasmModule module;
  final VoidCallback onCopyHash;
  final VoidCallback onDelete;
  final VoidCallback onSubmitTask;
  final VoidCallback onRegisterTool;

  const _ModuleCard({
    required this.module,
    required this.onCopyHash,
    required this.onDelete,
    required this.onSubmitTask,
    required this.onRegisterTool,
  });

  @override
  Widget build(BuildContext context) {
    final dt =
        DateTime.fromMillisecondsSinceEpoch(module.uploadedAt).toLocal();
    final dateStr =
        '${dt.day.toString().padLeft(2,'0')}.${dt.month.toString().padLeft(2,'0')}.${dt.year}  '
        '${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AetherThemeTokens.of(context).panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: AetherAccent.primary.withOpacity(0.2)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Başlık satırı
        Row(children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: AetherAccent.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.memory,
                color: AetherAccent.primary, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(module.filename,
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(dateStr,
                style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 11)),
          ])),
          // Sil
          InkWell(
            onTap: onDelete,
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.delete_outline,
                  color: AetherAdaptive.tertiary, size: 18),
            ),
          ),
        ]),
        const SizedBox(height: 10),

        // Hash kutusu
        InkWell(
          onTap: onCopyHash,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AetherAdaptive.faint,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AetherAdaptive.wash),
            ),
            child: Row(children: [
              Expanded(
                child: Text(
                  module.hash,
                  style: const TextStyle(
                      color: AetherColorPrimitives.teal400,
                      fontFamily: 'monospace',
                      fontSize: 11,
                      letterSpacing: 0.3),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.copy,
                  color: AetherAccent.primary, size: 14),
            ]),
          ),
        ),
        const SizedBox(height: 10),

        // Alt bilgi + task butonu
        Row(children: [
          _Chip(label: _sizeStr(module.size), icon: Icons.data_usage),
          const Spacer(),
          IconButton(
            onPressed: onRegisterTool,
            icon: const Icon(Icons.smart_toy_outlined, size: 18),
            color: AetherAccent.primary,
            tooltip: context.l10n.wasmRegisterAgentTool,
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: 4),
          InkWell(
            onTap: onSubmitTask,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AetherAccent.primary.withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: AetherAccent.primary.withOpacity(0.4)),
              ),
              child: Row(children: [
                const Icon(Icons.send, color: AetherAccent.primary, size: 13),
                const SizedBox(width: 5),
                Text(context.l10n.submitTask,
                    style: const TextStyle(
                        color: AetherAccent.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
              ]),
            ),
          ),
        ]),
      ]),
    );
  }

  String _sizeStr(int b) {
    if (b < 1024) return '${b}B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)}KB';
    return '${(b / 1024 / 1024).toStringAsFixed(2)}MB';
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final IconData icon;
  const _Chip({required this.label, required this.icon});
  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, color: AetherAdaptive.tertiary, size: 12),
    const SizedBox(width: 4),
    Text(label,
        style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 11)),
  ]);
}
