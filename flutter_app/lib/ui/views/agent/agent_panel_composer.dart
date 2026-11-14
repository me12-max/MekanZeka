part of 'agent_panel.dart';

class _CapabilityStrip extends StatelessWidget {
  const _CapabilityStrip({
    required this.expanded,
    required this.selected,
    required this.onToggleExpand,
    required this.onToggleCap,
  });

  final bool expanded;
  final Set<String> selected;
  final VoidCallback onToggleExpand;
  final void Function(String id, bool on) onToggleCap;

  @override
  Widget build(BuildContext context) {

    final t = AetherThemeTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final warning =
        isLight ? AetherLightStatus.warning : AetherStatus.warning;

    return Container(
      decoration: BoxDecoration(
        color: t.chrome,
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggleExpand,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AetherSpacing.sm,
                vertical: 6,
              ),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, size: 14, color: t.textSecondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      context.l10n.permissionsSummary(localizedCapabilitySummary(selected, context.l10n)),
                      style: AetherTypography.uiMicro.copyWith(
                        color: t.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    expanded
                        ? Icons.expand_less
                        : Icons.expand_more,
                    size: 16,
                    color: t.textTertiary,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AetherSpacing.sm,
                0,
                AetherSpacing.sm,
                8,
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in kAgentCapabilities)
                    FilterChip(
                      label: Text(
                        localizedCapabilityLabel(c, context.l10n),
                        style: AetherTypography.uiMicro.copyWith(
                          color: selected.contains(c.id)
                              ? t.onAccent
                              : t.textPrimary,
                        ),
                      ),
                      selected: selected.contains(c.id),
                      onSelected: (on) => onToggleCap(c.id, on),
                      selectedColor: t.accent,
                      checkmarkColor: t.onAccent,
                      backgroundColor: t.elevated,
                      side: BorderSide(
                        color: selected.contains(c.id) ? t.accent : t.border,
                      ),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                ],
              ),
            ),
            for (final c in kAgentCapabilities)
              if (c.sensitive && selected.contains(c.id))
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          size: 14, color: warning),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${localizedCapabilityLabel(c, context.l10n)}: ${localizedCapabilityDescription(c, context.l10n)}',
                          style: AetherTypography.uiMicro.copyWith(
                            color: warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

// ── Composer (+ attachments) ─────────────────────────────────────────────────

class _Composer extends StatefulWidget {
  const _Composer({
    required this.enabled,
    required this.onSubmit,
    required this.previewIntent,
  });

  /// Yazarken (gecikmeli) niyet özeti; hata/null → kart gösterilmez.
  final Future<IntentPreview?> Function(String text) previewIntent;

  final bool enabled;
  /// `true` dönerse mesaj kabul edildi (alan temizlenir); `false` ise kullanıcı
  /// vazgeçti ve yazdığı metin korunur.
  final Future<bool> Function(
    String text,
    List<AgentMessageAttachment> attachments,
  ) onSubmit;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _controller = TextEditingController();
  final List<AgentMessageAttachment> _attachments = [];
  bool _picking = false;

  static const _maxFiles = 8;
  static const _maxBytes = 8 * 1024 * 1024; // 8 MB per file soft limit

  Timer? _debounce;
  IntentPreview? _preview;
  int _previewGen = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    _debounce?.cancel();
    final text = _controller.text.trim();
    if (text.length < 6) {
      if (_preview != null) setState(() => _preview = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 600), () async {
      final gen = ++_previewGen;
      IntentPreview? p;
      try {
        p = await widget.previewIntent(text);
      } catch (e, st) {
        AppLog.fine('Niyet önizlemesi alınamadı', e, st);
        p = null;
      }
      // Eski/iptal edilmiş yanıtı yok say.
      if (!mounted || gen != _previewGen) return;
      setState(() => _preview = p);
    });
  }

  bool _submitting = false;

  Future<void> _submit() async {
    if (!widget.enabled || _submitting) return;
    final text = _controller.text;
    if (text.trim().isEmpty && _attachments.isEmpty) return;
    _submitting = true;
    try {
      final accepted = await widget.onSubmit(
        text,
        List<AgentMessageAttachment>.from(_attachments),
      );
      if (!accepted || !mounted) return;
      _controller.clear();
      _previewGen++;
      setState(() {
        _attachments.clear();
        _preview = null;
      });
    } finally {
      _submitting = false;
    }
  }

  Future<void> _pickFiles() async {
    if (!widget.enabled || _picking) return;
    setState(() => _picking = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withData: false,
        withReadStream: false,
      );
      if (result == null || !mounted) return;
      final next = <AgentMessageAttachment>[..._attachments];
      for (final f in result.files) {
        if (next.length >= _maxFiles) break;
        final name = f.name;
        if (name.isEmpty) continue;
        if (f.size > _maxBytes) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.l10n.fileExceedsLimit(name),
              ),
            ),
          );
          continue;
        }
        // Avoid duplicate paths/names
        if (next.any((a) => a.path == f.path && a.name == name)) continue;
        next.add(AgentMessageAttachment(
          name: name,
          path: f.path,
          sizeBytes: f.size,
        ));
      }
      setState(() {
        _attachments
          ..clear()
          ..addAll(next);
      });
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _removeAttachment(int index) {
    setState(() => _attachments.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    final borderSide = BorderSide(color: t.border);
    final focusSide = BorderSide(color: t.accent, width: 1.5);

    return Container(
      padding: const EdgeInsets.all(AetherSpacing.sm),
      decoration: BoxDecoration(
        color: t.chrome,
        border: Border(top: BorderSide(color: t.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_preview != null && widget.enabled) _IntentCard(preview: _preview!),
          if (_attachments.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < _attachments.length; i++)
                    InputChip(
                      avatar: Icon(Icons.insert_drive_file_outlined,
                          size: 14, color: t.accent),
                      label: Text(
                        _attachments[i].name,
                        style: AetherTypography.uiMicro.copyWith(
                          color: t.textPrimary,
                        ),
                      ),
                      onDeleted:
                          widget.enabled ? () => _removeAttachment(i) : null,
                      deleteIconColor: t.textTertiary,
                      backgroundColor: t.elevated,
                      side: BorderSide(color: t.border),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                icon: _picking
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: t.accent,
                        ),
                      )
                    : const Icon(Icons.attach_file, size: 20),
                color: t.textSecondary,
                tooltip: context.l10n.attachFile,
                onPressed: widget.enabled && !_picking ? _pickFiles : null,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
              Expanded(
                child: TextField(
                  controller: _controller,
                  enabled: widget.enabled,
                  minLines: 1,
                  maxLines: 5,
                  style: AetherTypography.agentMessage.copyWith(
                    color: t.textPrimary,
                  ),
                  onSubmitted: widget.enabled ? (_) => _submit() : null,
                  decoration: InputDecoration(
                    hintText: widget.enabled
                        ? context.l10n.agentHintMessage
                        : 'Önce “Yeni oturum” başlatın',
                    hintStyle: AetherTypography.uiCaption.copyWith(
                      color: t.textTertiary,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: t.input,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AetherSpacing.sm,
                      vertical: AetherSpacing.sm,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: AetherRadius.inputR,
                      borderSide: borderSide,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AetherRadius.inputR,
                      borderSide: borderSide,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: AetherRadius.inputR,
                      borderSide: focusSide,
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: AetherRadius.inputR,
                      borderSide: borderSide,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AetherSpacing.xs),
              IconButton(
                icon: const Icon(AetherIcons.submit, size: 18),
                color: t.accent,
                tooltip: context.l10n.send,
                onPressed: widget.enabled ? _submit : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
