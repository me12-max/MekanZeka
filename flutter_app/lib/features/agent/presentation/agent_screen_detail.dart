part of 'agent_screen.dart';

class _AgentDetailSheet extends StatefulWidget {
  final rust.AgentStatusResponse agent;
  const _AgentDetailSheet({required this.agent});

  @override
  State<_AgentDetailSheet> createState() => _AgentDetailSheetState();
}

class _AgentDetailSheetState extends State<_AgentDetailSheet> {
  List<rust.AuditEvent>? _events;
  String? _eventsError;

  @override
  void initState() {
    super.initState();
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    try {
      final ev = await ServiceScope.read(context).agent.listAuditEvents(widget.agent.executionId);
      ev.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (!mounted) return;
      setState(() {
        _events = ev;
        _eventsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _eventsError = userFacingError(e, context.l10n));
    }
  }

  @override
  Widget build(BuildContext context) {
    final agent = widget.agent;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (_, ctrl) => Container(
        padding: const EdgeInsets.all(20),
        child: ListView(controller: ctrl, children: [
          // Handle
          Center(child: Container(width: 40, height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: AetherAdaptive.hairline,
                  borderRadius: BorderRadius.circular(2)))),
          Text(context.l10n.agentDetail,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),

          _DetailRow(context.l10n.executionId, agent.executionId),
          _DetailRow(context.l10n.agentId,     agent.agentId),
          _DetailRow(context.l10n.statusLabel,        agent.status),
          _DetailRow(context.l10n.objective,        agent.objective),
          if (agent.error != null)
            _DetailRow(context.l10n.errorLabel, agent.error!, valueColor: AetherStatus.danger),

          if (agent.status == 'pending_approval') ...[
            const SizedBox(height: 8),
            SizedBox(width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(context, MaterialPageRoute<void>(
                      builder: (_) => const ApprovalsScreen()));
                },
                icon: const Icon(Icons.gpp_maybe_outlined),
                label: Text(context.l10n.awaitingApprovalGoTo),
              ),
            ),
          ],

          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: Text(context.l10n.eventHistory,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold)),
            ),
            IconButton(
              tooltip: context.l10n.refresh,
              icon: const Icon(Icons.refresh, color: AetherAdaptive.tertiary, size: 20),
              onPressed: _loadEvents,
            ),
          ]),
          ..._buildEvents(),

          const SizedBox(height: 16),
          SizedBox(width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: agent.executionId));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.executionIdCopied),
                  duration: Duration(seconds: 1),
                ));
              },
              icon: const Icon(Icons.copy, size: 16, color: AetherAccent.primary),
              label: Text(context.l10n.copyExecutionId,
                  style: TextStyle(color: AetherAccent.primary)),
              style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AetherAccent.primary)),
            ),
          ),
        ]),
      ),
    );
  }

  List<Widget> _buildEvents() {
    if (_eventsError != null) {
      return [
        Text(context.l10n.eventsReadFailed('$_eventsError'),
            style: const TextStyle(color: AetherStatus.warning, fontSize: 12)),
      ];
    }
    final events = _events;
    if (events == null) {
      return const [
        Padding(
          padding: EdgeInsets.all(12),
          child: AetherLoadingView(),
        ),
      ];
    }
    if (events.isEmpty) {
      return [
        Text(context.l10n.noEventsForExecution,
            style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 12)),
      ];
    }
    return [for (final e in events) AuditTile(event: e)];
  }
}

// ── Yardımcı widget'lar ───────────────────────────────────────

class _StepChip extends StatelessWidget {
  final String label;
  final int value;
  final bool selected;
  final VoidCallback onTap;
  const _StepChip({required this.label, required this.value,
      required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: selected ? AetherAccent.primary : AetherColorPrimitives.neutral300,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label,
          style: TextStyle(
              color: selected ? AetherAccent.onAccent : AetherAdaptive.tertiary,
              fontSize: 12, fontWeight: FontWeight.w600)),
    ),
  );
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _DetailRow(this.label, this.value, {this.valueColor});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AetherColorPrimitives.neutral300,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 110,
          child: Text(label,
              style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 13))),
      Expanded(child: Text(value,
          style: TextStyle(
              color: valueColor,
              fontSize: 13, fontWeight: FontWeight.w500))),
    ]),
  );
}

InputDecoration _inputDeco(String label, String hint) => InputDecoration(
  labelText: label,
  hintText: hint,
  labelStyle: const TextStyle(color: AetherAdaptive.tertiary),
  hintStyle: const TextStyle(color: AetherAdaptive.tertiary),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: AetherAdaptive.hairline),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: AetherAccent.primary),
  ),
  filled: true,
  fillColor: AetherColorPrimitives.neutral300,
);
