import 'dart:async';

import 'package:flutter/material.dart';

import '../../../application/services/frb_terminal_service.dart';
import '../../../application/services/terminal_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../state/app_state.dart';
import '../../design/aether_theme.dart';
import '../../widgets/terminal_confirm_dialog.dart';

class TerminalView extends StatefulWidget {
  const TerminalView({
    super.key,
    required this.state,
    required this.terminal,
  });

  final AppState state;
  final TerminalService terminal;

  @override
  State<TerminalView> createState() => _TerminalViewState();
}

class _TerminalViewState extends State<TerminalView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _log = StringBuffer();
  StreamSubscription<String>? _sub;
  String? _sessionId;

  @override
  void initState() {
    super.initState();
    _ensureSession();
  }

  Future<bool> _confirm(List<String> argv, String reason) async {
    if (!mounted) return false;
    final ok = await showTerminalConfirmDialog(
      context,
      argv: argv,
      reason: reason,
    );
    return ok == true;
  }

  Future<void> _ensureSession() async {
    widget.terminal.confirmHandler = _confirm;
    var id = widget.state.terminal.activeSessionId;
    id ??= await widget.terminal.createSession();
    _sessionId = id;
    _sub?.cancel();
    _sub = widget.terminal.output(id).listen((chunk) {
      setState(() {
        _log.write(chunk);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    });
    // Seed buffer if FRB service
    final t = widget.terminal;
    if (t is FrbTerminalService) {
      setState(() {
        _log.clear();
        _log.write(t.bufferOf(id!));
      });
    }
  }

  @override
  void dispose() {
    if (widget.terminal.confirmHandler == _confirm) {
      widget.terminal.confirmHandler = null;
    }
    _sub?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final line = _input.text;
    _input.clear();
    final id = _sessionId;
    if (id == null) return;
    await widget.terminal.write(id, '$line\n');
  }

  @override
  Widget build(BuildContext context) {

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.all(AetherSpacing.sm),
            child: SelectableText(
              _log.toString(),
              style: AetherTypography.terminal.copyWith(
                color: AetherThemeTokens.of(context).textPrimary,
              ),
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: AetherThemeTokens.of(context).border))),
          padding: const EdgeInsets.symmetric(horizontal: AetherSpacing.sm),
          child: TextField(
            controller: _input,
            style: AetherTypography.terminal.copyWith(
              color: AetherThemeTokens.of(context).textPrimary,
            ),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: context.l10n.enterCommandHint,
              hintStyle: AetherTypography.terminal.copyWith(
                color: AetherThemeTokens.of(context).textTertiary,
              ),
              isDense: true,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ),
      ],
    );
  }
}
