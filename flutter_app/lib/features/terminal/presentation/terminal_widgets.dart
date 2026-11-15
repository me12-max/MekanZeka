part of 'terminal_screen.dart';

class _Hint extends StatelessWidget {
  const _Hint({this.env});

  final EnvironmentCapabilities? env;

  @override
  Widget build(BuildContext context) {
    final embedded = env?.isEmbedded ?? false;
    final commands = env?.builtinCommands ?? const <String>[];
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AetherSpacing.xl),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.terminal, size: 52, color: AetherAdaptive.tertiary),
          const SizedBox(height: AetherSpacing.md),
          Text(context.l10n.singleLineCommand,
              style: TextStyle(color: AetherAdaptive.secondary, fontSize: 16)),
          const SizedBox(height: AetherSpacing.xs),
          if (embedded) ...[
            Text(
              context.l10n.builtinCommandsList(commands.join(', ')),
              textAlign: TextAlign.center,
              style:
                  const TextStyle(color: AetherAdaptive.secondary, fontSize: 12),
            ),
            const SizedBox(height: AetherSpacing.sm),
          ],
          Text(
            context.l10n.terminalHelpText,
            textAlign: TextAlign.center,
            style: TextStyle(color: AetherAdaptive.tertiary, fontSize: 12),
          ),
        ]),
      ),
    );
  }
}

class _EntryView extends StatelessWidget {
  final _Entry entry;
  final void Function(String command) onReuse;
  const _EntryView({required this.entry, required this.onReuse});

  (String, Color) _badge(BuildContext context) {
    final l10n = context.l10n;
    switch (entry.status) {
      case _Status.running:
        return (l10n.terminalStatusRunning, AetherAdaptive.secondary);
      case _Status.done:
        return (l10n.terminalStatusDone, AetherStatus.success);
      case _Status.failed:
        return (l10n.terminalStatusFailed, AetherStatus.danger);
      case _Status.denied:
        return (l10n.terminalStatusDenied, AetherStatus.danger);
      case _Status.cancelled:
        return (l10n.terminalStatusCancelled, AetherStatus.warning);
      case _Status.error:
        return (l10n.terminalStatusError, AetherStatus.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (label, color) = _badge(context);
    final out = limitLines(entry.output);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AetherThemeTokens.of(context).chrome,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AetherAdaptive.faint),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: InkWell(
              onTap: () => onReuse(entry.command),
              child: Text('\$ ${entry.command}',
                  style: const TextStyle(
                      
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
            ),
          ),
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 11, fontWeight: FontWeight.bold)),
        ]),
        if (entry.output.isNotEmpty) ...[
          const SizedBox(height: 6),
          SelectableText(out,
              style: TextStyle(
                  color: entry.status == _Status.done
                      ? AetherAdaptive.secondary
                      : color,
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.35)),
        ] else if (entry.status == _Status.done) ...[
          const SizedBox(height: 6),
          Text(context.l10n.terminalNoOutput,
              style: TextStyle(color: AetherAdaptive.tertiary, fontSize: 11)),
        ],
        if (entry.truncated)
          Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(context.l10n.outputTruncated,
                style: TextStyle(color: AetherAdaptive.tertiary, fontSize: 11)),
          ),
        if (entry.output.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: entry.output));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(context.l10n.outputCopied),
                    duration: Duration(seconds: 1)));
              },
              icon: const Icon(Icons.copy, size: 14),
              label: Text(context.l10n.copy, style: TextStyle(fontSize: 11)),
            ),
          ),
      ]),
    );
  }
}
