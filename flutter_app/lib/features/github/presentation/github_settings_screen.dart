// ============================================================
// AetherOS — GitHub ayarları ekranı
// Repo, token ve workflow tetikleme için izinli dallar.
// ============================================================

import 'package:flutter/material.dart';

import '../../../core/app_error.dart';
import '../../../ui/design/aether_theme.dart';
import '../../../ui/widgets/aether_state_views.dart';
import '../data/github_service.dart';
import '../../../l10n/app_localizations.dart';

class GithubSettingsScreen extends StatefulWidget {
  const GithubSettingsScreen({super.key});
  @override
  State<GithubSettingsScreen> createState() => _GithubSettingsScreenState();
}

class _GithubSettingsScreenState extends State<GithubSettingsScreen> {
  final _repo = TextEditingController();
  final _token = TextEditingController();
  final _branches = TextEditingController(text: 'main');

  bool _loading = true;
  bool _busy = false;
  bool _hasToken = false;
  bool _showToken = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _repo.dispose();
    _token.dispose();
    _branches.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final saved = await GithubService.load();
    if (!mounted) return;
    setState(() {
      if (saved != null) {
        _repo.text = saved.repo;
        _branches.text = saved.branches.join(', ');
        _hasToken = saved.hasToken;
      }
      _loading = false;
    });
  }

  void _report(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) _report(userFacingError(e, context.l10n), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _run(() async {
        await GithubService.save(
          repo: _repo.text,
          token: _token.text,
          branches: GithubService.parseBranches(_branches.text),
        );
        _token.clear();
        final saved = await GithubService.load();
        if (!mounted) return;
        setState(() => _hasToken = saved?.hasToken ?? false);
        _report(context.l10n.githubSaveOk);
      });

  Future<void> _test() => _run(() async {
        final summary = await GithubService.test();
        _report('Bağlantı tamam: $summary');
      });

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.githubRemoveConfirmTitle),
        content: Text(context.l10n.githubRemoveConfirmBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.githubDismiss),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await GithubService.clear();
      if (!mounted) return;
      setState(() {
        _repo.clear();
        _token.clear();
        _branches.text = 'main';
        _hasToken = false;
      });
      _report('Bağlantı silindi.');
    });
  }

  @override
  Widget build(BuildContext context) {

    final t = AetherThemeTokens.of(context);
    return Scaffold(
      backgroundColor: t.canvas,
      appBar: AppBar(
        backgroundColor: t.chrome,
        foregroundColor: t.textPrimary,
        elevation: 0,
        title: Text(
          context.l10n.githubTitle,
          style: AetherTypography.uiSubtitle.copyWith(color: t.textPrimary),
        ),
      ),
      body: _loading
          ? const AetherLoadingView()
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  context.l10n.githubActionsInfo,
                  style: AetherTypography.uiCaption.copyWith(
                    color: t.textSecondary,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _repo,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: context.l10n.githubRepo,
                    hintText: 'akilos/Yeniaet',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _token,
                  obscureText: !_showToken,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: context.l10n.githubToken,
                    hintText: _hasToken
                        ? context.l10n.githubTokenStored
                        : 'github_pat_…',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _showToken ? context.l10n.hide : context.l10n.show,
                      icon: Icon(
                        _showToken ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => _showToken = !_showToken),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _branches,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: context.l10n.githubAllowedBranches,
                    helperText:
                        context.l10n.githubAllowedBranchesHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 18),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(
                      _message!,
                      style: AetherTypography.uiCaption.copyWith(
                        color: _messageIsError
                            ? AetherStatus.danger
                            : AetherStatus.success,
                        height: 1.4,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: _busy ? null : _save,
                        child: Text(context.l10n.save),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy || !_hasToken ? null : _test,
                        child: Text(context.l10n.githubTestConnection),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: _busy || !_hasToken ? null : _remove,
                  child: Text(context.l10n.githubRemoveConnection),
                ),
              ],
            ),
    );
  }
}
