// AetherOS — Submit Task (token-aware, AOS-UI ops polish)

import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';

import '../../../application/service_scope.dart';
import '../../../core/app_error.dart';
import '../../../ui/design/aether_theme.dart';
import 'task_list_screen.dart';

class SubmitTaskScreen extends StatefulWidget {
  const SubmitTaskScreen({super.key, this.prefilledHash, this.embedded = false});

  final String? prefilledHash;
  /// When true (Workbench sidebar), hide AppBar.
  final bool embedded;

  @override
  State<SubmitTaskScreen> createState() => _SubmitTaskScreenState();
}

class _SubmitTaskScreenState extends State<SubmitTaskScreen> {
  final _entrypointCtrl = TextEditingController(text: 'run');
  final _hashCtrl = TextEditingController();
  String _priority = 'normal';
  int _timeoutMs = 30000;
  int _maxRetries = 3;
  bool _loading = false;
  String? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.prefilledHash != null && widget.prefilledHash!.isNotEmpty) {
      _hashCtrl.text = widget.prefilledHash!;
    }
  }

  @override
  void dispose() {
    _entrypointCtrl.dispose();
    _hashCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _result = null;
      _error = null;
    });
    try {
      final taskId = await ServiceScope.of(context).task.submit(
        entrypoint: _entrypointCtrl.text.trim(),
        wasmModuleHash: _hashCtrl.text.trim(),
        priority: _priority,
        timeoutMs: _timeoutMs,
        maxRetries: _maxRetries,
      );
      if (!mounted) return;
      setState(() => _result = taskId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = userFacingError(e, context.l10n));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final success =
        isLight ? AetherLightStatus.success : AetherStatus.success;
    final danger = isLight ? AetherLightStatus.danger : AetherStatus.danger;

    return Scaffold(
      backgroundColor: t.canvas,
      appBar: widget.embedded ? null : AppBar(
        backgroundColor: t.chrome,
        foregroundColor: t.textPrimary,
        elevation: 0,
        title: Text(
          context.l10n.newTask,
          style: AetherTypography.uiSubtitle.copyWith(color: t.textPrimary),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(context, 'Entrypoint fonksiyonu'),
            _field(context, controller: _entrypointCtrl, hint: 'run'),
            const SizedBox(height: 16),
            _label(context, 'WASM Modül Hash (opsiyonel)'),
            _field(
              context,
              controller: _hashCtrl,
              hint: 'SHA-256 hex (64 karakter) — boş bırakılabilir',
            ),
            const SizedBox(height: 16),
            _label(context, 'Öncelik'),
            _PrioritySelector(
              value: _priority,
              onChanged: (v) => setState(() => _priority = v),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label(context, 'Timeout (ms)'),
                      _picker(
                        context,
                        value: _timeoutMs,
                        options: const [5000, 15000, 30000, 60000],
                        onChanged: (v) => setState(() => _timeoutMs = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label(context, 'Max Retry'),
                      _picker(
                        context,
                        value: _maxRetries,
                        options: const [0, 1, 3, 5],
                        onChanged: (v) => setState(() => _maxRetries = v),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _loading ? null : _submit,
                icon: _loading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: t.onAccent,
                        ),
                      )
                    : const Icon(Icons.send),
                label: Text(_loading ? 'Gönderiliyor…' : 'Gönder'),
              ),
            ),
            const SizedBox(height: 20),
            if (_result != null) ...[
              _ResultBox(
                label: context.l10n.taskAccepted,
                content: _result!,
                color: success,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pushReplacement(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const TaskListScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.list_alt, size: 18),
                  label: Text(context.l10n.goToTaskList),
                ),
              ),
            ],
            if (_error != null)
              _ResultBox(
                label: context.l10n.taskErrorMark,
                content: _error!,
                color: danger,
              ),
          ],
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String text) {
    final t = AetherThemeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: AetherTypography.uiCaption.copyWith(
          color: t.textSecondary,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _field(
    BuildContext context, {
    required TextEditingController controller,
    required String hint,
  }) {
    final t = AetherThemeTokens.of(context);
    return TextField(
      controller: controller,
      style: AetherTypography.uiBody.copyWith(color: t.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
        filled: true,
        fillColor: t.input,
        border: OutlineInputBorder(
          borderRadius: AetherRadius.inputR,
          borderSide: BorderSide(color: t.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AetherRadius.inputR,
          borderSide: BorderSide(color: t.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AetherRadius.inputR,
          borderSide: BorderSide(color: t.accent, width: 1.5),
        ),
      ),
    );
  }

  Widget _picker(
    BuildContext context, {
    required int value,
    required List<int> options,
    required ValueChanged<int> onChanged,
  }) {
    final t = AetherThemeTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: t.input,
        borderRadius: AetherRadius.inputR,
        border: Border.all(color: t.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: options.contains(value) ? value : options.first,
          dropdownColor: t.popup,
          style: AetherTypography.uiBody.copyWith(color: t.textPrimary),
          items: options
              .map((o) => DropdownMenuItem(value: o, child: Text('$o')))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class _PrioritySelector extends StatelessWidget {
  const _PrioritySelector({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final danger = isLight ? AetherLightStatus.danger : AetherStatus.danger;
    final warning =
        isLight ? AetherLightStatus.warning : AetherStatus.warning;
    final success =
        isLight ? AetherLightStatus.success : AetherStatus.success;
    final info = isLight ? AetherLightStatus.info : AetherStatus.info;

    final opts = <(String, String, Color)>[
      ('critical', 'Critical', danger),
      ('high', 'High', warning),
      ('normal', 'Normal', success),
      ('low', 'Low', info),
    ];

    return Row(
      children: opts.map((o) {
        final (key, label, color) = o;
        final sel = value == key;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              onTap: () => onChanged(key),
              borderRadius: AetherRadius.smR,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: sel ? color.withOpacity(0.12) : t.elevated,
                  borderRadius: AetherRadius.smR,
                  border: Border.all(color: sel ? color : t.border),
                ),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AetherTypography.uiCaption.copyWith(
                    color: sel ? color : t.textSecondary,
                    fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _ResultBox extends StatelessWidget {
  const _ResultBox({
    required this.label,
    required this.content,
    required this.color,
  });

  final String label;
  final String content;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: AetherRadius.cardR,
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AetherTypography.uiLabel.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            content,
            style: AetherTypography.codeSmall.copyWith(
              color: t.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
