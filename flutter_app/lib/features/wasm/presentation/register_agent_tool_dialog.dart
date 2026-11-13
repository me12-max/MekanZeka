import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../ui/design/aether_theme.dart';

typedef AgentToolChoice = ({String name, String entrypoint});

/// WASM modülünü agent aracı olarak kaydederken ad + giriş noktası ister.
/// İptalde `null`.
Future<AgentToolChoice?> showRegisterAgentToolDialog(
  BuildContext context, {
  required String initialName,
  required String initialEntrypoint,
  List<String> exports = const [],
}) {
  return showDialog<AgentToolChoice>(
    context: context,
    builder: (_) => _RegisterAgentToolDialog(
      initialName: initialName,
      initialEntrypoint: initialEntrypoint,
      exports: exports,
    ),
  );
}

class _RegisterAgentToolDialog extends StatefulWidget {
  const _RegisterAgentToolDialog({
    required this.initialName,
    required this.initialEntrypoint,
    required this.exports,
  });

  final String initialName;
  final String initialEntrypoint;
  final List<String> exports;

  @override
  State<_RegisterAgentToolDialog> createState() =>
      _RegisterAgentToolDialogState();
}

class _RegisterAgentToolDialogState extends State<_RegisterAgentToolDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _entry = TextEditingController(text: widget.initialEntrypoint);

  static final _nameRe = RegExp(r'^[a-z][a-z0-9_]{0,47}$');

  @override
  void dispose() {
    _name.dispose();
    _entry.dispose();
    super.dispose();
  }

  bool get _valid =>
      _nameRe.hasMatch(_name.text.trim()) && _entry.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return AlertDialog(
      backgroundColor: t.panel,
      title: Text(context.l10n.wasmRegisterAgentTool),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.registerToolInfo,
              style: AetherTypography.uiCaption.copyWith(color: t.textSecondary),
            ),
            const SizedBox(height: AetherSpacing.md),
            TextField(
              controller: _name,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.l10n.toolName,
                helperText: context.l10n.toolNameHint,
                errorText: _name.text.isEmpty || _nameRe.hasMatch(_name.text.trim())
                    ? null
                    : 'Geçersiz ad',
              ),
            ),
            const SizedBox(height: AetherSpacing.sm),
            TextField(
              controller: _entry,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: context.l10n.entryPoint),
            ),
            if (widget.exports.isNotEmpty) ...[
              const SizedBox(height: AetherSpacing.sm),
              Wrap(
                spacing: 6,
                children: [
                  for (final e in widget.exports)
                    ActionChip(
                      label: Text(e),
                      onPressed: () => setState(() => _entry.text = e),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.dialogDismiss),
        ),
        FilledButton(
          onPressed: _valid
              ? () => Navigator.pop(
                    context,
                    (name: _name.text.trim(), entrypoint: _entry.text.trim()),
                  )
              : null,
          child: Text(context.l10n.save),
        ),
      ],
    );
  }
}
