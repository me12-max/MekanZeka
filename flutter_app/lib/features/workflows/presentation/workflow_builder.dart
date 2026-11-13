part of 'workflow_screen.dart';

class _WorkflowStep {
  String id;
  String name;
  String kind = 'wasm';   // wasm | agent | ai | task
  String entrypoint = 'run';
  // Değiştirilebilir liste: bağımlılık seçici .add/.remove çağırıyor.
  List<String> dependsOn = <String>[];
  bool retryable = false;

  _WorkflowStep({required this.id, required this.name});
}

class _WorkflowBuilderSheet extends StatefulWidget {
  final void Function(rust.WorkflowStartResponse, List<rust.WorkflowStepRequest>) onCreated;
  const _WorkflowBuilderSheet({required this.onCreated});
  @override State<_WorkflowBuilderSheet> createState() => _WorkflowBuilderSheetState();
}

class _WorkflowBuilderSheetState extends State<_WorkflowBuilderSheet> {
  final _nameCtrl = TextEditingController(text: 'my-workflow');
  final List<_WorkflowStep> _steps = [];
  bool   _submitting = false;
  String? _error;
  int    _stepCounter = 1;

  @override
  void dispose() { _nameCtrl.dispose(); super.dispose(); }

  void _addStep() {
    setState(() => _steps.add(_WorkflowStep(
      id:   's$_stepCounter',
      name: context.l10n.stepLabel(_stepCounter),
    )));
    _stepCounter++;
  }

  void _removeStep(int index) {
    setState(() {
      final removedId = _steps[index].id;
      _steps.removeAt(index);
      // Silinen adıma bağlı kalan tüm bağımlılıkları temizle; aksi halde
      // backend'e artık var olmayan bir step id'si gönderilir.
      for (final step in _steps) {
        step.dependsOn = step.dependsOn
            .where((id) => id != removedId)
            .toList();
      }
    });
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _error = context.l10n.workflowNameRequired);
      return;
    }
    if (_steps.isEmpty) {
      setState(() => _error = context.l10n.stepsRequired);
      return;
    }
    setState(() { _submitting = true; _error = null; });

    final steps = _steps.map((s) => rust.WorkflowStepRequest(
      id:         s.id,
      name:       s.name,
      kind:       s.kind,
      entrypoint: s.entrypoint.isEmpty ? null : s.entrypoint,
      dependsOn:  s.dependsOn,
      retryable:  s.retryable,
    )).toList();

    try {
      final resp = await ServiceScope.of(context).workflow.start(name: _nameCtrl.text.trim(), steps: steps);
      if (mounted) {
        Navigator.pop(context);
        widget.onCreated(resp, steps);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.workflowStarted),
          backgroundColor: AetherStatus.warning,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() { _submitting = false; _error = userFacingError(e, context.l10n); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (_, ctrl) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: ListView(controller: ctrl, padding: const EdgeInsets.all(20), children: [
          // Handle
          Center(child: Container(width: 40, height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: AetherAdaptive.hairline,
                  borderRadius: BorderRadius.circular(2)))),

          Text(context.l10n.newWorkflow,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),

          // Ad
          TextField(
            controller: _nameCtrl,
            style: const TextStyle(),
            decoration: _inputDeco(context.l10n.workflowName, 'my-workflow'),
          ),
          const SizedBox(height: 20),

          // Adımlar başlık
          Row(children: [
            Text(context.l10n.steps, style: TextStyle(
                color: AetherAdaptive.secondary, fontSize: 15, fontWeight: FontWeight.w600)),
            const Spacer(),
            TextButton.icon(
              onPressed: _addStep,
              icon: const Icon(Icons.add, size: 16, color: AetherStatus.warning),
              label: Text(context.l10n.addStep,
                  style: TextStyle(color: AetherStatus.warning)),
            ),
          ]),

          if (_steps.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AetherColorPrimitives.neutral300,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AetherAdaptive.faint),
              ),
              child: Text(context.l10n.workflowBuilderHint,
                style: TextStyle(color: AetherAdaptive.tertiary, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            )
          else
            ...List.generate(_steps.length, (i) =>
                _StepCard(
                  step: _steps[i],
                  index: i,
                  availableIds: _steps.sublist(0, i).map((s) => s.id).toList(),
                  onRemove: () => _removeStep(i),
                  onChanged: () => setState(() {}),
                )),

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
                  : const Icon(Icons.play_arrow),
              label: Text(_submitting ? context.l10n.starting : context.l10n.runWorkflow,
                  style: const TextStyle(fontSize: 16)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AetherStatus.warning,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Adım kartı (builder içi) ──────────────────────────────────

class _StepCard extends StatelessWidget {
  final _WorkflowStep step;
  final int index;
  final List<String> availableIds;
  final VoidCallback onRemove;
  final VoidCallback onChanged;
  const _StepCard({required this.step, required this.index,
      required this.availableIds, required this.onRemove,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AetherColorPrimitives.neutral300,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AetherAdaptive.faint),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Başlık
        Row(children: [
          Container(
            width: 24, height: 24,
            decoration: BoxDecoration(
              color: AetherStatus.warning.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: Center(child: Text('${index + 1}',
                style: const TextStyle(color: AetherStatus.warning,
                    fontSize: 11, fontWeight: FontWeight.bold))),
          ),
          const SizedBox(width: 8),
          Expanded(child: TextFormField(
            initialValue: step.name,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: context.l10n.stepName,
              hintStyle: const TextStyle(color: AetherAdaptive.tertiary),
              border: InputBorder.none,
              isDense: true,
            ),
            onChanged: (v) { step.name = v; onChanged(); },
          )),
          IconButton(
            icon: const Icon(Icons.close, color: AetherAdaptive.tertiary, size: 18),
            onPressed: onRemove,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ]),
        const Divider(color: AetherAdaptive.faint),

        // Tür seçimi
        Row(children: [
          Text(context.l10n.kindLabel, style: TextStyle(color: AetherAdaptive.tertiary, fontSize: 12)),
          const SizedBox(width: 8),
          ...['wasm', 'agent', 'ai', 'task'].map((k) => _KindChip(
            label: k,
            selected: step.kind == k,
            onTap: () { step.kind = k; onChanged(); },
          )),
        ]),
        const SizedBox(height: 8),

        // Entrypoint
        TextFormField(
          initialValue: step.entrypoint,
          style: const TextStyle(fontSize: 12),
          decoration: InputDecoration(
            labelText: context.l10n.entrypoint,
            labelStyle: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 12),
            hintText: 'run',
            hintStyle: const TextStyle(color: AetherAdaptive.tertiary),
            border: OutlineInputBorder(),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: AetherAdaptive.faint),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: BorderSide(color: AetherStatus.warning),
            ),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          ),
          onChanged: (v) { step.entrypoint = v; onChanged(); },
        ),

        // Bağımlılıklar
        if (availableIds.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(children: [
            Padding(
              padding: const EdgeInsets.only(right: 6, top: 4),
              child: Text(context.l10n.waitLabel, style: const TextStyle(color: AetherAdaptive.tertiary, fontSize: 12)),
            ),
            ...availableIds.map((id) {
              final selected = step.dependsOn.contains(id);
              return InkWell(
                onTap: () {
                  if (selected) {
                    step.dependsOn.remove(id);
                  } else {
                    step.dependsOn.add(id);
                  }
                  onChanged();
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 4, top: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: selected
                        ? AetherStatus.warning.withOpacity(0.2)
                        : AetherThemeTokens.of(context).panel,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: selected
                          ? AetherStatus.warning
                          : AetherAdaptive.hairline,
                    ),
                  ),
                  child: Text(id,
                      style: TextStyle(
                          color: selected
                              ? AetherStatus.warning
                              : AetherAdaptive.tertiary,
                          fontSize: 11)),
                ),
              );
            }),
          ]),
        ],
      ]),
    );
  }
}

// ── Workflow listesi kartı ─────────────────────────────────────

