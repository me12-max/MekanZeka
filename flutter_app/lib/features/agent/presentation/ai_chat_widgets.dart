part of 'ai_chat_screen.dart';

class _ApiKeyWarning extends StatelessWidget {
  final VoidCallback onSetup;
  const _ApiKeyWarning({required this.onSetup});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    color: AetherStatus.warning.withOpacity(0.08),
    child: Row(children: [
      const Icon(Icons.warning_amber, color: AetherStatus.warning, size: 18),
      const SizedBox(width: 8),
      Expanded(child: Text(
        context.l10n.noActiveAiModel,
        style: TextStyle(color: AetherStatus.warning, fontSize: 12),
      )),
      TextButton(
        onPressed: onSetup,
        style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8)),
        child: Text(context.l10n.setUp,
            style: TextStyle(
                color: AetherStatus.warning,
                fontWeight: FontWeight.bold, fontSize: 12)),
      ),
    ]),
  );
}

// ── Boş sohbet ─────────────────────────────────────────────

class _EmptyChat extends StatelessWidget {
  final ValueChanged<String> onQuickPrompt;
  const _EmptyChat({required this.onQuickPrompt});

  static const _prompts = [
    ('💡', 'WASM modülü nedir, nasıl çalışır?'),
    ('📝', 'Basit bir toplama fonksiyonu için WAT kodu yaz'),
    ('⚙️', 'İki adımlı bir workflow JSON örneği üret'),
    ('🔧', 'AetherOS task önceliklerini açıkla'),
  ];

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 64, height: 64,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [AetherAccent.primary, AetherColorPrimitives.blue400],
                begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.auto_awesome,
              color: AetherAccent.onAccent, size: 32),
        ),
        const SizedBox(height: 16),
        Text(context.l10n.aiAssistant,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(
          context.l10n.askAboutAutomation,
          style: TextStyle(color: AetherAdaptive.tertiary, fontSize: 12),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        ..._prompts.map((p) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            onTap: () => onQuickPrompt(p.$2),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AetherThemeTokens.of(context).panel,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AetherAdaptive.faint),
              ),
              child: Row(children: [
                Text(p.$1, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 10),
                Expanded(child: Text(p.$2,
                    style: const TextStyle(
                        color: AetherAdaptive.secondary, fontSize: 12))),
              ]),
            ),
          ),
        )),
      ]),
    ),
  );
}

// ── Mesaj balonu ───────────────────────────────────────────

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;
  /// Doluysa (yalnız kullanıcı mesajları) "Agent ile yap" düğmesi çıkar.
  final VoidCallback? onRunAsAgent;
  const _MessageBubble({required this.message, this.onRunAsAgent});

  bool get _isUser => message.role == MessageRole.user;

  @override
  Widget build(BuildContext context) => Align(
    alignment: _isUser ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _isUser
            ? AetherAccent.primary
            : AetherThemeTokens.of(context).panel,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(14),
          topRight: const Radius.circular(14),
          bottomLeft: Radius.circular(_isUser ? 14 : 4),
          bottomRight: Radius.circular(_isUser ? 4 : 14),
        ),
        border: _isUser ? null : Border.all(color: AetherAdaptive.faint),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(message.text,
            style: TextStyle(
                color: _isUser ? AetherAccent.onAccent : AetherAdaptive.secondary,
                fontSize: 13, height: 1.4)),
        const SizedBox(height: 4),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(_timeStr(message.timestamp),
              style: TextStyle(
                  color: (_isUser ? AetherAccent.onAccent : AetherAdaptive.tertiary)
                      .withOpacity(0.5),
                  fontSize: 10)),
          if (onRunAsAgent != null) ...[
            const SizedBox(width: 10),
            InkWell(
              onTap: onRunAsAgent,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.smart_toy_outlined, color: AetherAdaptive.secondary, size: 13),
                SizedBox(width: 3),
                Text(context.l10n.doWithAgent,
                    style: TextStyle(color: AetherAdaptive.secondary, fontSize: 10)),
              ]),
            ),
          ],
          if (!_isUser) ...[
            const SizedBox(width: 8),
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: message.text));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(context.l10n.copied),
                  backgroundColor: AetherAccent.primary,
                  duration: Duration(seconds: 1),
                ));
              },
              child: const Icon(Icons.copy,
                  color: AetherAdaptive.tertiary, size: 12),
            ),
          ],
        ]),
      ]),
    ),
  );

  String _timeStr(DateTime t) =>
      '${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}';
}

// ── Yazıyor göstergesi ─────────────────────────────────────

class _TypingIndicator extends StatefulWidget {
  const _TypingIndicator();
  @override
  State<_TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<_TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        duration: const Duration(milliseconds: 1200), vsync: this)
      ..repeat();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AetherThemeTokens.of(context).panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AetherAdaptive.faint),
      ),
      child: Row(mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) => AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) {
          final t = (_ctrl.value - i * 0.2) % 1.0;
          final scale = 0.5 + 0.5 * (1 - (t - 0.5).abs() * 2).clamp(0, 1);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Transform.scale(
              scale: scale,
              child: Container(
                width: 6, height: 6,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle, color: AetherAccent.primary),
              ),
            ),
          );
        },
      ))),
    ),
  );
}

// ── Girdi çubuğu ───────────────────────────────────────────

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool loading;
  final VoidCallback onSend;

  const _InputBar({
    required this.controller,
    required this.loading,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
        12, 10, 12, 10 + MediaQuery.of(context).padding.bottom),
    decoration: BoxDecoration(
      color: AetherThemeTokens.of(context).canvas,
      border: Border(top: BorderSide(color: AetherAdaptive.faint)),
    ),
    child: Row(children: [
      Expanded(
        child: TextField(
          controller: controller,
          enabled: !loading,
          style: const TextStyle(fontSize: 13),
          minLines: 1,
          maxLines: 4,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => onSend(),
          decoration: InputDecoration(
            hintText: context.l10n.askQuestionHint,
            hintStyle: const TextStyle(color: AetherAdaptive.tertiary),
            filled: true,
            fillColor: AetherThemeTokens.of(context).panel,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide.none),
          ),
        ),
      ),
      const SizedBox(width: 8),
      InkWell(
        onTap: loading ? null : onSend,
        child: Container(
          width: 42, height: 42,
          decoration: BoxDecoration(
            color: loading
                ? AetherAdaptive.faint
                : AetherAccent.primary,
            shape: BoxShape.circle,
          ),
          child: loading
              ? const Padding(
                  padding: EdgeInsets.all(11),
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: AetherAdaptive.tertiary),
                )
              : const Icon(Icons.send, color: AetherAccent.onAccent, size: 18),
        ),
      ),
    ]),
  );
}
