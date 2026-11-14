part of 'settings_view.dart';

class _SectionHeader extends StatelessWidget {
  _SectionHeader({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AetherSpacing.sm),
      child: Text(
        label.toUpperCase(),
        style: AetherTypography.uiMicro.copyWith(
          color: t.textSecondary,
          letterSpacing: 0.7,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ChromeSwitch extends StatelessWidget {
  const _ChromeSwitch({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Semantics(
      label: title,
      toggled: value,
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          title,
          style: AetherTypography.uiBody.copyWith(color: t.textPrimary),
        ),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
              ),
        value: value,
        activeThumbColor: t.accent,
        onChanged: onChanged,
      ),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? footer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: AetherSpacing.md),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: AetherRadius.cardR,
        border: Border.all(color: t.border),
      ),
      child: Column(
        children: [
          ListTile(
            leading: Icon(icon, color: t.accent),
            title: Text(
              title,
              style: AetherTypography.uiBody.copyWith(
                color: t.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              subtitle,
              style: AetherTypography.uiCaption.copyWith(
                color: t.textTertiary,
              ),
            ),
            trailing: Icon(Icons.chevron_right, color: t.textTertiary),
            onTap: onTap,
          ),
          if (footer != null) ...[
            Divider(height: 1, color: t.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 14, color: t.textTertiary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      footer!,
                      style: AetherTypography.uiMicro.copyWith(
                        color: t.textTertiary,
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

/// Loads runtime info once via [ServiceScope]; degrades gracefully if missing.
class _RuntimeInfoCard extends StatefulWidget {
  const _RuntimeInfoCard();

  @override
  State<_RuntimeInfoCard> createState() => _RuntimeInfoCardState();
}

class _RuntimeInfoCardState extends State<_RuntimeInfoCard> {
  rust.RuntimeInfo? _info;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final services = ServiceScope.maybeOf(context);
    if (services == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'NO_SCOPE';
        });
      }
      return;
    }
    try {
      final info = await services.remote.runtimeInfo();
      if (!mounted) return;
      setState(() {
        _info = info;
        _loading = false;
        _error = null;
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = reportError(e, st, where: 'Ayarlar', l10n: context.l10n);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AetherSpacing.md),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: AetherRadius.cardR,
        border: Border.all(color: t.border),
      ),
      child: _loading
          ? const SizedBox(
              height: 28,
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          : _error != null || _info == null
              ? Row(
                  children: [
                    Icon(Icons.warning_amber_outlined,
                        size: 16, color: t.textTertiary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error == 'NO_SCOPE'
                            ? context.l10n.runtimeNoServiceScope
                            : (_error ?? context.l10n.runtimeUnavailable),
                        style: AetherTypography.uiCaption
                            .copyWith(color: t.textTertiary),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() => _loading = true);
                        _load();
                      },
                      child: Text(
                        context.l10n.refresh,
                        style: AetherTypography.uiCaption
                            .copyWith(color: t.accent),
                      ),
                    ),
                  ],
                )
              : Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _InfoChip(label: context.l10n.runtimeVersion, value: _info!.version),
                    _InfoChip(label: context.l10n.runtimeBackend, value: _info!.backend),
                    _InfoChip(
                        label: context.l10n.runtimeWorker, value: '${_info!.workerCount}'),
                    _InfoChip(
                      label: context.l10n.runtimeStatus,
                      value: _info!.isRunning ? context.l10n.runtimeActive : context.l10n.runtimeStopped,
                      color: _info!.isRunning
                          ? AetherStatus.success
                          : AetherStatus.danger,
                    ),
                  ],
                ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: AetherTypography.uiCaption.copyWith(color: t.textTertiary),
        ),
        Text(
          value,
          style: AetherTypography.uiCaption.copyWith(
            color: color ?? t.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _PlannedSection extends StatelessWidget {
  _PlannedSection({required this.title, required this.items});

  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    final t = AetherThemeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AetherSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AetherTypography.uiCaption.copyWith(
              color: t.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(AetherIcons.chevronRight,
                      size: 14, color: t.textTertiary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      item,
                      style: AetherTypography.uiBody.copyWith(
                        color: t.textTertiary,
                      ),
                    ),
                  ),
                  Text(
                    context.l10n.soon,
                    style: AetherTypography.uiMicro.copyWith(
                      color: t.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
