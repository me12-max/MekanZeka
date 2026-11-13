import 'package:flutter/material.dart';

import '../../../application/services/git_service.dart';
import '../../../state/app_state.dart';
import '../../../state/git_state.dart';
import '../../design/aether_theme.dart';
import '../../../l10n/app_localizations.dart';

class ScmView extends StatefulWidget {
  const ScmView({
    super.key,
    required this.state,
    required this.git,
    this.onOpenFile,
  });

  final AppState state;
  final GitService git;
  final Future<void> Function(String path)? onOpenFile;

  @override
  State<ScmView> createState() => _ScmViewState();
}

class _ScmViewState extends State<ScmView> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.state.git;
    final staged = g.changes.where((c) => c.staged).toList();
    final unstaged = g.changes.where((c) => !c.staged).toList();
    final errLower = g.error?.toLowerCase() ?? '';
    final noRepo = g.branch == null &&
        g.changes.isEmpty &&
        g.error != null &&
        (errLower.contains('not a git') ||
            errLower.contains('no repository') ||
            errLower.contains('not a repo') ||
            errLower.contains('no git'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(AetherSpacing.sm),
          child: Row(
            children: [
              Icon(AetherIcons.branch,
                  size: 14, color: AetherThemeTokens.of(context).textSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  g.branch ?? (noRepo ? context.l10n.noRepository : '—'),
                  style: AetherTypography.uiCaption.copyWith(
                    color: AetherThemeTokens.of(context).textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (g.isLoading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  icon: const Icon(AetherIcons.refresh, size: 16),
                  color: AetherThemeTokens.of(context).textSecondary,
                  onPressed: () => widget.git.refresh(),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                ),
            ],
          ),
        ),
        if (!noRepo)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AetherSpacing.sm),
            child: TextField(
              controller: _message,
              style: AetherTypography.uiBody
                  .copyWith(color: AetherThemeTokens.of(context).textPrimary),
              decoration: InputDecoration(
                hintText: context.l10n.commitMessage,
                isDense: true,
                suffixIcon: IconButton(
                  icon: const Icon(AetherIcons.check, size: 16),
                  onPressed: g.isLoading
                      ? null
                      : () async {
                          final msg = _message.text.trim();
                          if (msg.isEmpty) return;
                          await widget.git.commit(msg);
                          // Commit başarısızsa (servis hatayı state'e yazar)
                          // kullanıcının yazdığı mesaj korunur.
                          if (mounted && widget.git.state.error == null) {
                            _message.clear();
                          }
                        },
                ),
              ),
            ),
          ),
        if (g.error != null)
          Padding(
            padding: const EdgeInsets.all(AetherSpacing.sm),
            child: Text(
              g.error!,
              style: AetherTypography.uiMicro
                  .copyWith(color: AetherStatus.danger),
            ),
          ),
        Expanded(
          child: noRepo
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AetherSpacing.md),
                    child: Text(
                      context.l10n.noGitRepo,
                      textAlign: TextAlign.center,
                      style: AetherTypography.uiCaption.copyWith(
                        color: AetherThemeTokens.of(context).textTertiary,
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(AetherSpacing.sm),
                  children: [
                    if (staged.isEmpty && unstaged.isEmpty && !g.isLoading)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: AetherSpacing.md),
                        child: Text(
                          context.l10n.noChanges,
                          style: AetherTypography.uiCaption.copyWith(
                            color: AetherThemeTokens.of(context).textTertiary,
                          ),
                        ),
                      ),
                    _Section(
                      title: context.l10n.stagedHeader,
                      entries: staged,
                      onOpen: widget.onOpenFile,
                      onAction: (c) => widget.git.unstage(c.path),
                      actionLabel: context.l10n.unstage,
                    ),
                    _Section(
                      title: context.l10n.changesHeader,
                      entries: unstaged,
                      onOpen: widget.onOpenFile,
                      onAction: (c) => widget.git.stage(c.path),
                      actionLabel: context.l10n.stage,
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.entries,
    required this.onAction,
    required this.actionLabel,
    this.onOpen,
  });

  final String title;
  final List<GitChangeEntry> entries;
  final Future<void> Function(String path)? onOpen;
  final void Function(GitChangeEntry) onAction;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            '$title (${entries.length})',
            style: AetherTypography.uiMicro.copyWith(
              color: AetherThemeTokens.of(context).textTertiary,
              letterSpacing: 0.6,
            ),
          ),
        ),
        for (final e in entries)
          InkWell(
            onTap: onOpen == null ? null : () => onOpen!(e.path),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Text(
                    _letter(e.status),
                    style: AetherTypography.uiMicro.copyWith(
                      color: _color(context, e.status),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      e.path,
                      style: AetherTypography.fileName.copyWith(
                        color: AetherThemeTokens.of(context).textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () => onAction(e),
                    child: Text(
                      actionLabel,
                      style: AetherTypography.uiMicro.copyWith(
                        color: AetherThemeTokens.of(context).accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _letter(String s) => switch (s) {
        'added' => 'A',
        'modified' => 'M',
        'deleted' => 'D',
        'renamed' => 'R',
        'untracked' => 'U',
        'conflict' => 'C',
        _ => 'M',
      };

  Color _color(BuildContext context, String s) => switch (s) {
        'added' => AetherGit.colorOfFor(context, AetherGitChange.added),
        'modified' => AetherGit.colorOfFor(context, AetherGitChange.modified),
        'deleted' => AetherGit.colorOfFor(context, AetherGitChange.deleted),
        'untracked' => AetherGit.colorOfFor(context, AetherGitChange.untracked),
        'conflict' => AetherGit.colorOfFor(context, AetherGitChange.conflict),
        _ => AetherThemeTokens.of(context).textSecondary,
      };
}
