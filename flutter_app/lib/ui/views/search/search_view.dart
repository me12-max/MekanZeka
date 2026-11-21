import 'package:flutter/material.dart';

import '../../../application/services/workspace_service.dart';
import '../../../core/app_error.dart';
import '../../../state/app_state.dart';
import '../../design/mekan_theme.dart';
import '../../../l10n/app_localizations.dart';

class SearchView extends StatefulWidget {
  const SearchView({
    super.key,
    required this.state,
    required this.workspace,
    required this.onOpenResult,
  });

  final AppState state;
  final WorkspaceService workspace;
  final void Function(String path, int line) onOpenResult;

  @override
  State<SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<SearchView> {
  final _query = TextEditingController();
  List<SearchHit> _hits = [];
  bool _searching = false;
  String? _error;
  bool _hasRun = false;

  /// Monotonic generation to ignore stale async results.
  int _searchGen = 0;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final q = _query.text.trim();
    final gen = ++_searchGen;

    if (q.isEmpty) {
      if (!mounted) return;
      setState(() {
        _hits = [];
        _searching = false;
        _error = null;
        _hasRun = false;
      });
      return;
    }

    setState(() {
      _searching = true;
      _error = null;
      _hasRun = true;
    });

    try {
      final hits = await widget.workspace.search(q);
      if (!mounted || gen != _searchGen) return;
      setState(() {
        _hits = hits;
        _searching = false;
        _error = null;
      });
    } catch (e, st) {
      if (!mounted || gen != _searchGen) return;
      setState(() {
        _hits = [];
        _searching = false;
        _error = reportError(e, st, where: 'Arama', l10n: context.l10n);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(MekanSpacing.sm),
          child: TextField(
            controller: _query,
            style: MekanTypography.uiBody.copyWith(color: MekanThemeTokens.of(context).textPrimary),
            decoration: InputDecoration(
              hintText: context.l10n.navSearch,
              isDense: true,
              suffixIcon: IconButton(
                icon: const Icon(MekanIcons.search, size: 16),
                onPressed: _run,
              ),
            ),
            onSubmitted: (_) => _run(),
          ),
        ),
        if (_searching) const LinearProgressIndicator(minHeight: 2),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _body() {
    if (_searching) {
      return const SizedBox.shrink();
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(MekanSpacing.md),
        child: Text(
          _error!,
          style: MekanTypography.uiCaption.copyWith(
            color: Theme.of(context).brightness == Brightness.light
                ? MekanLightStatus.danger
                : MekanStatus.danger,
          ),
        ),
      );
    }
    if (_hasRun && _hits.isEmpty) {
      return Center(
        child: Text(
          context.l10n.searchNoResults,
          style: MekanTypography.uiCaption.copyWith(
            color: MekanThemeTokens.of(context).textTertiary,
          ),
        ),
      );
    }
    if (!_hasRun) {
      return Center(
        child: Text(
          context.l10n.searchEmptyPrompt,
          style: MekanTypography.uiCaption.copyWith(
            color: MekanThemeTokens.of(context).textTertiary,
          ),
        ),
      );
    }
    return ListView.builder(
      itemCount: _hits.length,
      itemBuilder: (context, i) {
        final h = _hits[i];
        final name = h.path.split('/').last;
        return InkWell(
          onTap: () => widget.onOpenResult(h.path, h.line),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: MekanSpacing.md,
              vertical: MekanSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$name:${h.line}',
                  style: MekanTypography.fileName.copyWith(
                    color: MekanThemeTokens.of(context).accent,
                  ),
                ),
                Text(
                  h.preview,
                  style: MekanTypography.codeSmall.copyWith(
                    color: MekanThemeTokens.of(context).textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
