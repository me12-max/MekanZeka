import 'dart:async';

import '../../api/aetheros_api.dart';
import '../../src/rust/api/aetheros.dart' as rust;
import '../../state/terminal_state.dart';
import 'terminal_service.dart';

/// Terminal backend via existing AetherApi.terminalCheck / terminalRun.
///
/// Not a full PTY yet — interactive shell will use aetheros-terminal over FRB
/// when that surface is exposed. This service runs one-shot commands with the
/// same policy engine as the agent terminal tool.
typedef TerminalCheckFn = Future<rust.TerminalCheck> Function(String line);
typedef TerminalRunFn = Future<rust.TerminalRunResult> Function(
  String line, {
  required bool confirmed,
});

typedef ShellOpenFn = Future<int> Function({required bool confirmed});
typedef ShellRunFn = Future<rust.TerminalRunResult> Function(
  int shellId,
  String line, {
  required bool confirmed,
});
typedef ShellCloseFn = Future<void> Function(int shellId);

class FrbTerminalService implements TerminalService {
  /// Fonksiyonlar test için enjekte edilebilir (Rust köprüsü gerekmez).
  FrbTerminalService({
    TerminalCheckFn? checkFn,
    TerminalRunFn? runFn,
    ShellOpenFn? shellOpenFn,
    ShellRunFn? shellRunFn,
    ShellCloseFn? shellCloseFn,
  })  : _checkFn = checkFn ?? AetherApi.terminalCheck,
        _runFn = runFn ?? AetherApi.terminalRun,
        _shellOpenFn = shellOpenFn ?? AetherApi.terminalShellOpen,
        _shellRunFn = shellRunFn ?? AetherApi.terminalShellRun,
        _shellCloseFn = shellCloseFn ?? AetherApi.terminalShellClose;

  final ShellOpenFn _shellOpenFn;
  final ShellRunFn _shellRunFn;
  final ShellCloseFn _shellCloseFn;

  /// Rust'ın verdiği, henüz kapatılmamış shell kimlikleri (dispose'ta sızıntı olmasın).
  final _openShells = <int>{};

  @override
  TerminalConfirmHandler? confirmHandler;

  final TerminalCheckFn _checkFn;
  final TerminalRunFn _runFn;

  /// Per-session command that received an 'ask' verdict. `confirm <cmd>` is
  /// honoured only when `<cmd>` equals this value, i.e. after the user has
  /// actually been shown the policy prompt.
  final _pendingConfirm = <String, String>{};

  TerminalState _state = const TerminalState();
  final _controller = StreamController<TerminalState>.broadcast();
  final _outputs = <String, StreamController<String>>{};
  final _buffers = <String, StringBuffer>{};

  @override
  TerminalState get state => _state;

  @override
  Stream<TerminalState> get changes => _controller.stream;

  void _emit(TerminalState next) {
    _state = next;
    if (!_controller.isClosed) _controller.add(next);
  }

  @override
  Future<String> createSession({String? cwd}) async {
    final id = 'term-${DateTime.now().millisecondsSinceEpoch}';
    final session = TerminalSessionState(
      id: id,
      title: 'Terminal',
      cwd: cwd,
      isRunning: false,
    );
    _outputs[id] = StreamController<String>.broadcast();
    _buffers[id] = StringBuffer();
    _emit(_state.copyWith(
      sessions: [..._state.sessions, session],
      activeSessionId: id,
    ));
    _push(id, 'AetherOS terminal — policy-checked commands\n\$ ');
    return id;
  }

  @override
  Stream<String> output(String sessionId) {
    return _outputs[sessionId]?.stream ?? const Stream.empty();
  }

  void _push(String sessionId, String text) {
    _buffers[sessionId]?.write(text);
    _outputs[sessionId]?.add(text);
  }

  String bufferOf(String sessionId) => _buffers[sessionId]?.toString() ?? '';

  /// Run a single command line through Rust policy + execution.
  Future<void> runCommand(String sessionId, String commandLine) async {
    var line = commandLine.trim();
    _push(sessionId, '$line\n');

    // Explicit confirm path: "confirm <command>" is accepted only for the
    // exact command that was previously answered with an 'ask' verdict.
    var wantsConfirm = false;
    const confirmPrefix = 'confirm ';
    if (line.toLowerCase().startsWith(confirmPrefix)) {
      wantsConfirm = true;
      line = line.substring(confirmPrefix.length).trim();
      if (line.isEmpty) {
        _push(sessionId, 'Usage: confirm <command>\n\$ ');
        return;
      }
    }
    final forceConfirmed =
        wantsConfirm && _pendingConfirm[sessionId] == line;
    _pendingConfirm.remove(sessionId);

    _emit(_state.copyWith(
      sessions: _state.sessions
          .map((s) => s.id == sessionId ? s.copyWith(isRunning: true) : s)
          .toList(),
    ));

    try {
      final check = await _checkFn(line);
      if (check.verdict == 'deny') {
        _push(sessionId, 'Denied: ${check.reason}\n\$ ');
        return;
      }

      var dialogConfirmed = false;
      final handler = confirmHandler;
      if (check.verdict == 'ask' && !forceConfirmed && handler != null) {
        // UI diyaloğu: kullanıcı komutu görüp açıkça onaylamalı.
        dialogConfirmed = await handler(check.argv, check.reason);
        if (!dialogConfirmed) {
          _push(sessionId, 'Çalıştırılmadı (onaylanmadı).\n\$ ');
          return;
        }
      }

      if (check.verdict == 'ask' && !forceConfirmed && !dialogConfirmed) {
        // Policy gate: never auto-approve.
        _pendingConfirm[sessionId] = line;
        _push(
          sessionId,
          'Onay gerekli: ${check.reason}\n'
          'Komut: $line\n'
          'Çalıştırmak için: confirm $line\n'
          '\$ ',
        );
        return;
      }

      // allow → confirmed:false (engine still enforces); ask+confirm → true
      final confirmed =
          check.verdict == 'ask' && (forceConfirmed || dialogConfirmed);
      final result = await _runFn(line, confirmed: confirmed);
      _push(sessionId, result.output);
      if (!result.output.endsWith('\n')) _push(sessionId, '\n');
      if (result.truncated) _push(sessionId, '[output truncated]\n');
      _push(sessionId, '\$ ');
    } catch (e) {
      _push(sessionId, 'Error: $e\n\$ ');
    } finally {
      _emit(_state.copyWith(
        sessions: _state.sessions
            .map((s) => s.id == sessionId ? s.copyWith(isRunning: false) : s)
            .toList(),
      ));
    }
  }

  @override
  Future<void> write(String sessionId, String data) async {
    // Treat writes that end with newline as a full command.
    if (data.endsWith('\n') || data.endsWith('\r')) {
      await runCommand(sessionId, data.trim());
    } else {
      _push(sessionId, data);
    }
  }

  @override
  Future<void> disposeSession(String sessionId) async {
    await _outputs.remove(sessionId)?.close();
    _buffers.remove(sessionId);
    _pendingConfirm.remove(sessionId);
    final sessions = _state.sessions.where((s) => s.id != sessionId).toList();
    _emit(_state.copyWith(
      sessions: sessions,
      activeSessionId: sessions.isEmpty ? null : sessions.last.id,
    ));
  }

  @override
  Future<rust.EnvironmentCapabilities> environmentCapabilities() =>
      AetherApi.environmentCapabilities();

  @override
  Future<rust.TerminalCheck> check(String commandLine) =>
      AetherApi.terminalCheck(commandLine);

  @override
  Future<rust.TerminalRunResult> run(
    String commandLine, {
    required bool confirmed,
  }) =>
      AetherApi.terminalRun(commandLine, confirmed: confirmed);

  /// Onay diyaloğundan SONRA çağrılır; `confirmed:false` ise Rust reddeder
  /// (hata istisna olarak yukarı çıkar, sessizce yutulmaz).
  @override
  Future<int> shellOpen({required bool confirmed}) async {
    final id = await _shellOpenFn(confirmed: confirmed);
    _openShells.add(id);
    return id;
  }

  @override
  Future<rust.TerminalRunResult> shellRun(
    int shellId,
    String commandLine, {
    required bool confirmed,
  }) =>
      _shellRunFn(shellId, commandLine, confirmed: confirmed);

  @override
  Future<void> shellClose(int shellId) async {
    // Hata olsa bile yerel kaydı düşür; aksi halde dispose tekrar dener.
    try {
      await _shellCloseFn(shellId);
    } finally {
      _openShells.remove(shellId);
    }
  }

  @override
  void dispose() {
    for (final id in _openShells.toList()) {
      // ignore: discarded_futures
      _shellCloseFn(id).catchError((_) {});
    }
    _openShells.clear();
    for (final c in _outputs.values) {
      c.close();
    }
    _outputs.clear();
    _controller.close();
  }
}
