part of 'remote_screen.dart';

class _NodeCard extends StatelessWidget {
  final rust.ClusterNode node;
  const _NodeCard({required this.node});

  @override
  Widget build(BuildContext context) {
    final healthy = node.healthy;
    final color   = healthy
        ? MekanStatus.success
        : MekanStatus.danger;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MekanThemeTokens.of(context).panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Üst satır
        Row(children: [
          Container(
            width: 8, height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              node.address,
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontFamily: 'monospace'),
            ),
          ),
          Text(
            node.nodeId.substring(0, 8).toUpperCase(),
            style: const TextStyle(color: MekanAdaptive.tertiary,
                fontSize: 11, fontFamily: 'monospace'),
          ),
        ]),
        const SizedBox(height: 10),

        // Kapasiteler
        if (node.capabilities.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 4,
            children: node.capabilities.map((c) => _CapChip(c)).toList()),

        const SizedBox(height: 8),

        // Metrikler
        Row(children: [
          _Metric(label: 'CPU',
              value: '${node.cpuPercent.toStringAsFixed(1)}%',
              color: _cpuColor(node.cpuPercent)),
          const SizedBox(width: 16),
          _Metric(label: context.l10n.memory,
              value: '${node.memoryMb} MB',
              color: MekanAdaptive.secondary),
          const SizedBox(width: 16),
          _Metric(label: context.l10n.runningLabel,
              value: '${node.activeExecutions}',
              color: node.activeExecutions > 0
                  ? MekanAccent.primary
                  : MekanAdaptive.tertiary),
        ]),
      ]),
    );
  }

  Color _cpuColor(double pct) {
    if (pct < 50) return MekanStatus.success;
    if (pct < 80) return MekanStatus.warning;
    return MekanStatus.danger;
  }
}

// ── Node kayıt formu ──────────────────────────────────────────

class _RegisterNodeSheet extends StatefulWidget {
  final VoidCallback onRegistered;
  const _RegisterNodeSheet({required this.onRegistered});
  @override
  State<_RegisterNodeSheet> createState() => _RegisterNodeSheetState();
}

class _RegisterNodeSheetState extends State<_RegisterNodeSheet> {
  final _addrCtrl = TextEditingController(text: 'localhost:8081');
  final Set<String> _caps = {'wasm'};
  bool _submitting = false;
  String? _error;

  @override
  void dispose() { _addrCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_addrCtrl.text.trim().isEmpty) {
      setState(() => _error = context.l10n.addressRequired);
      return;
    }
    setState(() { _submitting = true; _error = null; });
    try {
      await ServiceScope.of(context).remote.registerNode(
        address:      _addrCtrl.text.trim(),
        capabilities: _caps.toList(),
      );
      if (mounted) {
        Navigator.pop(context);
        widget.onRegistered();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.nodeSaved),
          backgroundColor: MekanColorPrimitives.teal400,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _submitting = false; _error = userFacingError(e, context.l10n); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(color: MekanAdaptive.hairline,
                borderRadius: BorderRadius.circular(2))),
        Text(context.l10n.addNodeTitle,
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),

        TextField(
          controller: _addrCtrl,
          style: const TextStyle(fontFamily: 'monospace'),
          decoration: _inputDeco(context.l10n.nodeAddress, 'host:port'),
        ),
        const SizedBox(height: 16),

        // Kapasite seçimi
        Align(alignment: Alignment.centerLeft,
          child: Text(context.l10n.capabilities,
              style: const TextStyle(color: MekanAdaptive.secondary, fontSize: 13))),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: ['wasm', 'agent', 'ai', 'workflow', 'plugin']
            .map((c) => FilterChip(
              label: Text(c),
              selected: _caps.contains(c),
              onSelected: (v) => setState(() =>
                  v ? _caps.add(c) : _caps.remove(c)),
              selectedColor: MekanColorPrimitives.teal400.withOpacity(0.3),
              checkmarkColor: MekanColorPrimitives.teal400,
              labelStyle: TextStyle(
                  color: _caps.contains(c)
                      ? MekanColorPrimitives.teal400
                      : MekanAdaptive.tertiary,
                  fontSize: 12),
              backgroundColor: MekanColorPrimitives.neutral300,
              side: BorderSide(
                  color: _caps.contains(c)
                      ? MekanColorPrimitives.teal400
                      : MekanAdaptive.hairline),
            )).toList()),

        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!,
              style: const TextStyle(color: MekanStatus.danger, fontSize: 12)),
        ],
        const SizedBox(height: 20),

        SizedBox(width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: _submitting
                ? const SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: MekanAccent.onAccent))
                : const Icon(Icons.add_link, color: MekanAccent.onAccent),
            label: Text(_submitting ? 'Kaydediliyor…' : context.l10n.save,
                style: const TextStyle(color: MekanAccent.onAccent, fontSize: 16)),
            style: ElevatedButton.styleFrom(
              backgroundColor: MekanColorPrimitives.teal400,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ]),
    );
  }
}

// ── Küçük yardımcılar ─────────────────────────────────────────

class _EmptyNodes extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyNodes({required this.onAdd});
  @override
  Widget build(BuildContext context) => Center(child: Column(children: [
    const SizedBox(height: 32),
    const Icon(Icons.cloud_off, size: 56, color: MekanAdaptive.tertiary),
    const SizedBox(height: 12),
    Text(context.l10n.noRegisteredNodes,
        style: TextStyle(color: MekanAdaptive.tertiary, fontSize: 15)),
    const SizedBox(height: 6),
    Text(context.l10n.singleNodeMode,
        style: TextStyle(color: MekanAdaptive.tertiary, fontSize: 12)),
    const SizedBox(height: 20),
    ElevatedButton.icon(
      onPressed: onAdd,
      icon: const Icon(Icons.add, color: MekanAccent.onAccent),
      label: Text(context.l10n.addNode, style: TextStyle(color: MekanAccent.onAccent)),
      style: ElevatedButton.styleFrom(
        backgroundColor: MekanColorPrimitives.teal400,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  ]));
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _StatPill({required this.label, required this.value, required this.color});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color.withOpacity(0.3)),
    ),
    child: Column(children: [
      Text(value, style: TextStyle(
          color: color, fontSize: 16, fontWeight: FontWeight.bold)),
      Text(label, style: const TextStyle(
          color: MekanAdaptive.tertiary, fontSize: 10)),
    ]),
  );
}

class _CapChip extends StatelessWidget {
  final String label;
  const _CapChip(this.label);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: MekanColorPrimitives.teal400.withOpacity(0.15),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: MekanColorPrimitives.teal400.withOpacity(0.4)),
    ),
    child: Text(label,
        style: const TextStyle(
            color: MekanColorPrimitives.teal400, fontSize: 11,
            fontWeight: FontWeight.w600)),
  );
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _Metric({required this.label, required this.value, required this.color});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Text('$label: ', style: const TextStyle(color: MekanAdaptive.tertiary, fontSize: 12)),
    Text(value, style: TextStyle(
        color: color, fontSize: 12, fontWeight: FontWeight.w600)),
  ]);
}

InputDecoration _inputDeco(String label, String hint) => InputDecoration(
  labelText: label,
  hintText: hint,
  labelStyle: const TextStyle(color: MekanAdaptive.tertiary),
  hintStyle: const TextStyle(color: MekanAdaptive.tertiary),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: MekanAdaptive.hairline),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: MekanColorPrimitives.teal400),
  ),
  filled: true,
  fillColor: MekanColorPrimitives.neutral300,
);
