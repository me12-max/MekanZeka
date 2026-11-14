import 'package:flutter/material.dart';

import '../../../application/services/git_service.dart';
import '../../../core/app_error.dart';
import '../../../l10n/app_localizations.dart';
import '../../../src/rust/api/aetheros.dart' as rust;
import '../../design/aether_theme.dart';
import '../../widgets/aether_state_views.dart';

/// Shows unified diff for a path (staged or worktree).
class DiffView extends StatefulWidget {
  const DiffView({
    super.key,
    required this.path,
    required this.git,
    this.staged = false,
  });

  final String path;
  final bool staged;
  final GitService git;

  @override
  State<DiffView> createState() => _DiffViewState();
}

class _DiffViewState extends State<DiffView> {
  rust.GitDiffDto? _diff;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DiffView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || oldWidget.staged != widget.staged) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.git.diff(staged: widget.staged, path: widget.path);
      if (!mounted) return;
      setState(() {
        _diff = d;
        _loading = false;
      });
    } catch (e, st) {
      if (!mounted) return;
      setState(() {
        _error = reportError(e, st, where: 'Fark görünümü', l10n: context.l10n);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const AetherLoadingView();
    if (_error != null) {
      return AetherErrorView(message: _error, onRetry: _load);
    }
    final files = _diff?.files ?? const [];
    if (files.isEmpty) {
      return AetherEmptyView(title: context.l10n.noDiff);
    }
    return ListView(
      padding: const EdgeInsets.all(AetherSpacing.sm),
      children: [
        for (final f in files) ...[
          Text(
            f.path,
            style: AetherTypography.fileName
                .copyWith(color: AetherThemeTokens.of(context).accent),
          ),
          for (final h in f.hunks) ...[
            Text(
              h.header,
              style: AetherTypography.codeSmall
                  .copyWith(color: AetherThemeTokens.of(context).textTertiary),
            ),
            for (final line in h.lines)
              Container(
                width: double.infinity,
                color: AetherGit.diffLineBackground(context, line),
                child: Text(
                  line,
                  style: AetherTypography.diffLine.copyWith(
                    color: AetherGit.diffLineColor(context, line),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}
