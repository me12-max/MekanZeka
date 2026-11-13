part of 'agent_screen.dart';

class _NewAgentSheet extends StatefulWidget {
  final VoidCallback onCreated;
  final String? initialObjective;
  final Set<String> initialCaps;
  const _NewAgentSheet({
    required this.onCreated,
    this.initialObjective,
    this.initialCaps = const {},
  });
  @override State<_NewAgentSheet> createState() => _NewAgentSheetState();
}

class _NewAgentSheetState extends State<_NewAgentSheet> {
  final _objCtrl  = TextEditingController();
  // CI günlüğü okuyan / çok araç çağıran agent'lar için 10 adım & 4K çok dardı.
  int    _maxSteps   = 20;
  int    _maxTokens  = 32768;
  bool   _submitting = false;
  String? _error;
  final Set<String> _caps = {};

  @override
  void initState() {
    super.initState();
    final o = widget.initialObjective;
    if (o != null) _objCtrl.text = o;
    _caps.addAll(widget.initialCaps);
  }

  @override
  void dispose() { _objCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_objCtrl.text.trim().isEmpty) {
      setState(() => _error = context.l10n.objectiveRequired);
      return;
    }
    setState(() { _submitting = true; _error = null; });
    try {
      AppLog.breadcrumb('agent.ui.start');
      await ServiceScope.of(context).agent.startAgent(
        objective: _objCtrl.text.trim(),
        maxSteps:  _maxSteps,
        maxTokens: _maxTokens,
        capabilities: normalizeCapabilities(_caps),
      );
      if (mounted) {
        Navigator.pop(context);
        widget.onCreated();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.agentStarted),
          backgroundColor: AetherAccent.primary,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _submitting = false; _error = userFacingError(e, context.l10n); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Handle
        Container(width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
                color: AetherAdaptive.hairline,
                borderRadius: BorderRadius.circular(2))),
        Text(context.l10n.newAgentStart,
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 20),

        // Objective
        TextField(
          controller: _objCtrl,
          style: const TextStyle(),
          maxLines: 3,
          decoration: _inputDeco(context.l10n.objectiveDefinition,
              context.l10n.objectiveHint),
        ),
        const SizedBox(height: 16),

        // Max Steps
        Row(children: [
          Text(context.l10n.maxSteps, style: TextStyle(color: AetherAdaptive.secondary)),
          const Spacer(),
          _StepChip(label: '5',  value: 5,  selected: _maxSteps == 5,
              onTap: () => setState(() => _maxSteps = 5)),
          _StepChip(label: '10', value: 10, selected: _maxSteps == 10,
              onTap: () => setState(() => _maxSteps = 10)),
          _StepChip(label: '20', value: 20, selected: _maxSteps == 20,
              onTap: () => setState(() => _maxSteps = 20)),
          _StepChip(label: '50', value: 50, selected: _maxSteps == 50,
              onTap: () => setState(() => _maxSteps = 50)),
        ]),
        const SizedBox(height: 12),

        // Max Tokens
        Row(children: [
          Text(context.l10n.maxTokens, style: TextStyle(color: AetherAdaptive.secondary)),
          const Spacer(),
          _StepChip(label: '1K',  value: 1024,  selected: _maxTokens == 1024,
              onTap: () => setState(() => _maxTokens = 1024)),
          _StepChip(label: '4K',  value: 4096,  selected: _maxTokens == 4096,
              onTap: () => setState(() => _maxTokens = 4096)),
          _StepChip(label: '8K',  value: 8192,  selected: _maxTokens == 8192,
              onTap: () => setState(() => _maxTokens = 8192)),
          _StepChip(label: '32K', value: 32768, selected: _maxTokens == 32768,
              onTap: () => setState(() => _maxTokens = 32768)),
        ]),

        const SizedBox(height: 16),

        // Yetkiler (B11) — agent başlamadan ÖNCE, atomik verilir.
        Align(
          alignment: Alignment.centerLeft,
          child: Text(context.l10n.capabilitiesLabel, style: const TextStyle(color: AetherAdaptive.secondary)),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            for (final c in kAgentCapabilities)
              FilterChip(
                label: Text(localizedCapabilityLabel(c, context.l10n)),
                selected: _caps.contains(c.id),
                onSelected: _submitting
                    ? null
                    : (on) => setState(() {
                          if (on) { _caps.add(c.id); } else { _caps.remove(c.id); }
                        }),
              ),
          ]),
        ),
        for (final c in kAgentCapabilities)
          if (c.sensitive && _caps.contains(c.id))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.warning_amber_rounded,
                    size: 16, color: AetherStatus.warning),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${localizedCapabilityLabel(c, context.l10n)}: ${localizedCapabilityDescription(c, context.l10n)}',
                      style: const TextStyle(
                          color: AetherStatus.warning, fontSize: 11.5)),
                ),
              ]),
            ),

        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AetherStatus.danger, fontSize: 12)),
        ],
        const SizedBox(height: 20),

        SizedBox(width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: _submitting
                ? SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AetherThemeTokens.of(context).onAccent))
                : const Icon(Icons.play_arrow, color: AetherAccent.onAccent),
            label: Text(_submitting ? context.l10n.starting : context.l10n.start,
                style: const TextStyle(color: AetherAccent.onAccent, fontSize: 16)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AetherAccent.primary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ]),
    );
  }
}

// ── Agent kartı ───────────────────────────────────────────────

class _AgentCard extends StatelessWidget {
  final rust.AgentStatusResponse agent;
  final VoidCallback onTap;
  const _AgentCard({required this.agent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final status  = agent.status;
    final color   = _statusColor(status);
    final icon    = _statusIcon(status);
    final elapsed = _elapsed(agent.startedAt, agent.finishedAt);

    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AetherThemeTokens.of(context).panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                agent.executionId.substring(0, 8).toUpperCase(),
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontFamily: 'monospace'),
              ),
              const SizedBox(height: 2),
              Text(
                agent.objective.length > 60
                    ? '${agent.objective.substring(0, 60)}…'
                    : agent.objective,
                style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 12),
              ),
            ],
          )),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(status,
                  style: TextStyle(color: color, fontSize: 11,
                      fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 4),
            Text(elapsed, style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 11)),
          ]),
        ]),
      ),
    );
  }

  Color _statusColor(String s) => switch (s) {
    'completed' => AetherStatus.success,
    'failed'    => AetherStatus.danger,
    'running'   => AetherAccent.primary,
    _           => AetherAdaptive.tertiary,
  };

  IconData _statusIcon(String s) => switch (s) {
    'completed' => Icons.check_circle,
    'failed'    => Icons.error,
    'running'   => Icons.smart_toy,
    _           => Icons.hourglass_empty,
  };

  String _elapsed(int startMs, int? endMs) {
    final end   = endMs ?? DateTime.now().millisecondsSinceEpoch;
    final diff  = Duration(milliseconds: end - startMs);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s';
    if (diff.inMinutes < 60) return '${diff.inMinutes}dk';
    return '${diff.inHours}s';
  }
}

// ── Agent detay modal ─────────────────────────────────────────

