// ============================================================
// flutter_app/lib/screens/terminal_screen.dart
//
// Faz 2 — Terminal
//
// Kendi yazdığın TEK SATIR komut, agent'larla AYNI politika motorundan
// geçer:
//   • Yasaklı (örn. `sh -c ...`)  → çalışmaz, gerekçe gösterilir
//   • Serbest (örn. `ls`)         → doğrudan çalışır
//   • Onay gerekli (örn. `touch`) → sayfa içinde onay kutusu, sonra çalışır
//
// Shell yok: `&&`, `;`, `|`, `>` düz argüman sayılır. Komutlar uygulama
// çalışma klasöründe koşar. Her çalıştırma "Denetim Kayıtları"na düşer.
// Geçmiş yalnız bu açılışta bellekte tutulur.
// ============================================================

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:aetheros_app/src/rust/api/aetheros.dart'
    show EnvironmentCapabilities;

import '../../../application/service_scope.dart';
import '../../../application/services/terminal_service.dart';
import '../../../core/app_error.dart';
import '../../../core/app_log.dart';
import '../../../ui/design/aether_theme.dart';
import '../../../ui/widgets/terminal_confirm_dialog.dart';
import '../domain/terminal_format.dart';
import '../../../l10n/app_localizations.dart';
part 'terminal_widgets.dart';

enum _Status { running, done, failed, denied, cancelled, error }

class _Entry {
  final String command;
  _Status status = _Status.running;
  String output = '';
  bool truncated = false;
  _Entry(this.command);
}

class TerminalScreen extends StatefulWidget {
  const TerminalScreen({super.key});

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final List<_Entry> _entries = [];
  bool _busy = false;

  /// Çalışma ortamı yetenekleri; yüklenemezse null (varsayılan arayüz).
  EnvironmentCapabilities? _env;

  /// Açık etkileşimli shell'in Rust oturum kimliği (null = shell yok).
  int? _shellId;
  bool _shellBusy = false;

  /// dispose'ta `context` kullanılamaz; servis burada önbelleğe alınır.
  TerminalService? _svc;

  static bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS);

  bool get _canShell => canOfferShell(
        isDesktop: _isDesktop,
        isEmbedded: _env?.isEmbedded ?? true,
        pty: _env?.pty ?? false,
      );

  @override
  void initState() {
    super.initState();
    _loadEnvironment();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _svc = ServiceScope.of(context).terminal;
  }

  Future<void> _loadEnvironment() async {
    try {
      // initState'ten çağrılır: abonelikli `of` burada debug'da assert atar ve
      // aşağıdaki catch tarafından sessizce yutulurdu (_env hep null kalırdı).
      final env = await ServiceScope.read(context).terminal.environmentCapabilities();
      if (!mounted) return;
      setState(() => _env = env);
    } catch (e, st) {
      AppLog.fine('Terminal yetenekleri alınamadı', e, st);
      // Yetenek bilgisi yalnızca bilgilendirme amaçlı; alınamazsa sessizce geç.
    }
  }

  /// Kullanıcı açıkça onaylarsa shell açar (`confirmed: true`).
  Future<void> _openShell() async {
    if (_shellId != null || _shellBusy || !_canShell) return;
    final ok = await showTerminalConfirmDialog(
      context,
      argv: const [],
      title: context.l10n.openInteractiveShell,
      reason: context.l10n.terminalShellReason,
      confirmLabel: context.l10n.openShell,
      cancelLabel: context.l10n.dialogDismiss,
      isDestructive: false,
    );
    if (ok != true || !mounted) return;
    setState(() => _shellBusy = true);
    try {
      final id = await ServiceScope.of(context)
          .terminal
          .shellOpen(confirmed: true);
      if (!mounted) {
        // Ekran kapanmış; açılan oturumu sızdırma.
        await _svc?.shellClose(id);
        return;
      }
      setState(() => _shellId = id);
    } catch (e) {
      if (!mounted) return;
      final entry = _Entry(context.l10n.terminalShellOpenEntry)
        ..status = _Status.error
        ..output = userFacingError(e, context.l10n);
      setState(() => _entries.add(entry));
    } finally {
      if (mounted) setState(() => _shellBusy = false);
    }
  }

  Future<void> _closeShell() async {
    final id = _shellId;
    if (id == null) return;
    setState(() {
      _shellId = null; // önce arayüzü düşür: kapanış hatasında da tek seferlik
      _shellBusy = true;
    });
    try {
      await ServiceScope.of(context).terminal.shellClose(id);
    } catch (e) {
      if (!mounted) return;
      final entry = _Entry(context.l10n.terminalShellCloseEntry)
        ..status = _Status.error
        ..output = userFacingError(e, context.l10n);
      setState(() => _entries.add(entry));
    } finally {
      if (mounted) setState(() => _shellBusy = false);
    }
  }

  @override
  void dispose() {
    final id = _shellId;
    if (id != null) {
      // ignore: discarded_futures
      _svc?.shellClose(id).catchError((_) {});
    }
    _ctrl.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _submit([String? override]) async {
    final line = (override ?? _ctrl.text).trim();
    if (line.isEmpty || _busy) return;
    final l10n = context.l10n; // await'lerden önce al

    final entry = _Entry(line);
    setState(() {
      _busy = true;
      _entries.add(entry);
      _ctrl.clear();
    });
    _scrollToEnd();

    try {
      final chk = await ServiceScope.of(context).terminal.check(line);
      if (!mounted) return;
      switch (parseVerdict(chk.verdict)) {
        case TerminalVerdict.deny:
          entry.status = _Status.denied;
          entry.output = chk.reason;
        case TerminalVerdict.ask:
          final ok = await _confirm(chk.argv, chk.reason);
          if (ok != true) {
            entry.status = _Status.cancelled;
            entry.output = l10n.terminalNotApproved;
          } else {
            await _run(entry, line, confirmed: true);
          }
        case TerminalVerdict.allow:
          await _run(entry, line, confirmed: false);
      }
    } catch (e) {
      entry.status = _Status.error;
      entry.output = userFacingError(e, l10n);
    } finally {
      if (mounted) setState(() => _busy = false);
      _scrollToEnd();
    }
  }

  Future<void> _run(_Entry entry, String line, {required bool confirmed}) async {
    final svc = ServiceScope.of(context).terminal;
    final sid = _shellId;
    final r = sid == null
        ? await svc.run(line, confirmed: confirmed)
        : await svc.shellRun(sid, line, confirmed: confirmed);
    entry.status = r.success ? _Status.done : _Status.failed;
    entry.output = r.output;
    entry.truncated = r.truncated;
  }

  Future<bool?> _confirm(List<String> argv, String reason) {
    final l10n = context.l10n;
    return showTerminalConfirmDialog(
      context,
      argv: argv,
      reason: reason,
      title: l10n.confirmCommandTitle,
      confirmLabel: l10n.runAction,
      cancelLabel: l10n.dialogDismiss,
    );
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: AetherThemeTokens.of(context).canvas,
      appBar: AppBar(
        title: Text(context.l10n.terminalTitle),
        actions: [
          if (_env?.isEmbedded ?? false)
            Tooltip(
              message: context.l10n.builtinOnlyInfo,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: AetherSpacing.sm),
                child: Chip(
                  avatar: Icon(Icons.shield_outlined, size: 16),
                  label: Text(context.l10n.builtinMode),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          if (_canShell)
            _shellId == null
                ? IconButton(
                    icon: const Icon(Icons.terminal),
                    tooltip: context.l10n.openShellAsksApproval,
                    onPressed: (_busy || _shellBusy) ? null : _openShell,
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AetherSpacing.sm),
                    child: InputChip(
                      avatar: const Icon(Icons.circle,
                          size: 10, color: AetherStatus.success),
                      label: Text(context.l10n.shellOpen),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      deleteButtonTooltipMessage: context.l10n.terminalShellCloseTooltip,
                      onDeleted: (_busy || _shellBusy) ? null : _closeShell,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: context.l10n.clearScreen,
            onPressed: _entries.isEmpty
                ? null
                : () => setState(_entries.clear),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: _entries.isEmpty
              ? _Hint(env: _env)
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(AetherSpacing.lg),
                  itemCount: _entries.length,
                  itemBuilder: (_, i) => _EntryView(
                    entry: _entries[i],
                    onReuse: (cmd) {
                      _ctrl.text = cmd;
                      _ctrl.selection =
                          TextSelection.collapsed(offset: cmd.length);
                      _focus.requestFocus();
                    },
                  ),
                ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(
              horizontal: AetherSpacing.lg, vertical: 2),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              context.l10n.realCommandLineHint,
              style: TextStyle(color: AetherAdaptive.tertiary, fontSize: 11),
            ),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AetherSpacing.lg),
            children: [
              for (final c in kQuickCommands)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    label: Text(c,
                        style: const TextStyle(fontFamily: 'monospace')),
                    onPressed: _busy ? null : () => _submit(c),
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AetherSpacing.lg, 4, AetherSpacing.lg, AetherSpacing.md),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  enabled: !_busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _submit(),
                  style: const TextStyle(
                      
                      fontFamily: 'monospace',
                      fontSize: 14),
                  decoration: InputDecoration(
                    prefixText: '\$ ',
                    prefixStyle: const TextStyle(
                        color: AetherAccent.primary,
                        fontFamily: 'monospace'),
                    hintText: context.l10n.commandHint,
                    hintStyle: const TextStyle(
                        color: AetherAdaptive.tertiary, fontSize: 13),
                    filled: true,
                    fillColor: AetherAdaptive.wash,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _busy ? null : () => _submit(),
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.play_arrow),
                tooltip: context.l10n.runAction,
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

