part of 'aether_code_editor.dart';

// ── Find panel ────────────────────────────────────────────────────────────

class _AetherFindPanel extends StatefulWidget implements PreferredSizeWidget {
  const _AetherFindPanel({
    required this.controller,
    required this.readOnly,
    required this.capabilities,
  });

  final CodeFindController controller;
  final bool readOnly;
  final EditorCapabilities capabilities;

  static const double _marginTop = 6;
  static const double _marginBottom = 4;

  /// Panelin kendi yüksekliği (kenar boşlukları hariç).
  double get panelHeight => capabilities.compactChrome ? 44.0 : 52.0;

  /// re_editor metni bu kadar aşağı iter. Kenar boşlukları DAHİL olmalı; aksi
  /// halde panel kodun ilk satırının üstüne biner.
  ///
  /// Bul kapalıyken (denetleyici değeri null) panel yer kaplamaz: editör metni
  /// en üstten başlar. Açılınca (Ctrl+F / Bul eylemi) yer ayrılır.
  @override
  Size get preferredSize => controller.value == null
      ? Size.zero
      : Size.fromHeight(panelHeight + _marginTop + _marginBottom);

  @override
  State<_AetherFindPanel> createState() => _AetherFindPanelState();
}

class _AetherFindPanelState extends State<_AetherFindPanel> {
  late final TextEditingController _findCtrl;

  @override
  void initState() {
    super.initState();
    _findCtrl = TextEditingController(
      text: widget.controller.value?.option.pattern ?? '',
    );
    widget.controller.addListener(_onFindChanged);
  }

  void _onFindChanged() {
    if (!mounted) return;
    final pattern = widget.controller.value?.option.pattern ?? '';
    if (_findCtrl.text != pattern) _findCtrl.text = pattern;
    setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onFindChanged);
    _findCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.controller.value == null) return const SizedBox.shrink();
    final tokens = AetherThemeTokens.of(context);
    final caps = widget.capabilities;
    final target = caps.minTouchTarget;
    final replaceMode = widget.controller.value?.replaceMode == true;
    final matchCount = widget.controller.value?.result?.matches.length ?? 0;
    final matchIndex = widget.controller.value?.result?.index ?? -1;

    BoxConstraints iconConstraints() => BoxConstraints(
          minWidth: target,
          minHeight: target,
        );

    return Material(
      color: Colors.transparent,
      child: Container(
        height: widget.panelHeight,
        margin: const EdgeInsets.fromLTRB(
          12,
          _AetherFindPanel._marginTop,
          12,
          _AetherFindPanel._marginBottom,
        ),
        padding: EdgeInsets.symmetric(horizontal: caps.compactChrome ? 6 : 8),
        decoration: BoxDecoration(
          color: tokens.elevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: tokens.chrome, width: 1),
          boxShadow: const [
            BoxShadow(
              color: AetherAdaptive.faint,
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(Icons.search, size: 16, color: tokens.textSecondary),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _findCtrl,
                style: AetherTypography.code.copyWith(
                  fontSize: 13,
                  color: tokens.textPrimary,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: context.l10n.find,
                  hintStyle:
                      TextStyle(color: tokens.textTertiary, fontSize: 13),
                  contentPadding: EdgeInsets.symmetric(
                    vertical: caps.compactChrome ? 8 : 10,
                  ),
                ),
                onChanged: (v) {
                  final opt = widget.controller.value?.option ??
                      const CodeFindOption(
                        pattern: '',
                        caseSensitive: false,
                        regex: false,
                      );
                  widget.controller.value = CodeFindValue(
                    option: CodeFindOption(
                      pattern: v,
                      caseSensitive: opt.caseSensitive,
                      regex: opt.regex,
                    ),
                    result: null,
                    searching: true,
                    replaceMode: replaceMode,
                  );
                },
                onSubmitted: (_) => widget.controller.nextMatch(),
                textInputAction: TextInputAction.search,
              ),
            ),
            if (matchCount > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '${matchIndex + 1}/$matchCount',
                  style:
                      TextStyle(fontSize: 11, color: tokens.textSecondary),
                ),
              ),
            IconButton(
              icon: Icon(Icons.keyboard_arrow_up,
                  size: 18, color: tokens.textSecondary),
              padding: EdgeInsets.zero,
              constraints: iconConstraints(),
              tooltip: context.l10n.previous,
              onPressed: () => widget.controller.previousMatch(),
            ),
            IconButton(
              icon: Icon(Icons.keyboard_arrow_down,
                  size: 18, color: tokens.textSecondary),
              padding: EdgeInsets.zero,
              constraints: iconConstraints(),
              tooltip: context.l10n.next,
              onPressed: () => widget.controller.nextMatch(),
            ),
            if (!widget.readOnly)
              IconButton(
                icon: Icon(
                  replaceMode
                      ? Icons.find_replace
                      : Icons.find_replace_outlined,
                  size: 16,
                  color:
                      replaceMode ? tokens.accent : tokens.textSecondary,
                ),
                padding: EdgeInsets.zero,
                constraints: iconConstraints(),
                tooltip: replaceMode ? 'Hide replace' : 'Replace',
                onPressed: () => widget.controller.toggleMode(),
              ),
            IconButton(
              icon:
                  Icon(Icons.close, size: 16, color: tokens.textSecondary),
              padding: EdgeInsets.zero,
              constraints: iconConstraints(),
              tooltip: context.l10n.close,
              onPressed: () => widget.controller.close(),
            ),
          ],
        ),
      ),
    );
  }
}
