import 'dart:async';

import '../../src/rust/api/mekanzeka.dart' as rust;
import '../../state/terminal_state.dart';

/// Politika `ask` dediğinde kullanıcıdan onay alan geri çağrım (arayüz kurar).
/// `true` → komut çalıştırılır.
typedef TerminalConfirmHandler = Future<bool> Function(
  List<String> argv,
  String reason,
);

abstract class TerminalService {
  /// Workbench terminal paneli, `ask` kararlarında onay penceresi açmak için
  /// bunu atar. Atanmamışsa servis komutu çalıştırmaz ve `confirm <komut>`
  /// yazılmasını ister.
  TerminalConfirmHandler? get confirmHandler;
  set confirmHandler(TerminalConfirmHandler? handler);

  TerminalState get state;
  Stream<TerminalState> get changes;
  Future<String> createSession({String? cwd});
  Future<void> write(String sessionId, String data);
  Future<void> disposeSession(String sessionId);
  Stream<String> output(String sessionId);

  /// One-shot policy check + run (legacy TerminalScreen).
  Future<rust.EnvironmentCapabilities> environmentCapabilities();
  Future<rust.TerminalCheck> check(String commandLine);
  Future<rust.TerminalRunResult> run(String commandLine, {required bool confirmed});

  /// Etkileşimli shell (yalnız masaüstü). Mobilde arayüz bunları ÇAĞIRMAZ;
  /// çağrılırsa Rust açık hata döner. Kimlik Rust `session_id`'sidir.
  Future<int> shellOpen({required bool confirmed});
  Future<rust.TerminalRunResult> shellRun(
    int shellId,
    String commandLine, {
    required bool confirmed,
  });
  Future<void> shellClose(int shellId);

  void dispose();
}

class StubTerminalService implements TerminalService {
  @override
  TerminalConfirmHandler? confirmHandler;

  TerminalState _state = const TerminalState();
  final _controller = StreamController<TerminalState>.broadcast();
  final _outputs = <String, StreamController<String>>{};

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
    final session = TerminalSessionState(id: id, cwd: cwd, isRunning: true);
    _outputs[id] = StreamController<String>.broadcast();
    _emit(_state.copyWith(
      sessions: [..._state.sessions, session],
      activeSessionId: id,
    ));
    return id;
  }

  @override
  Future<void> write(String sessionId, String data) async {
    _outputs[sessionId]?.add(data);
  }

  @override
  Future<void> disposeSession(String sessionId) async {
    await _outputs.remove(sessionId)?.close();
    _emit(_state.copyWith(
      sessions: _state.sessions.where((s) => s.id != sessionId).toList(),
    ));
  }

  @override
  Stream<String> output(String sessionId) =>
      _outputs[sessionId]?.stream ?? const Stream.empty();

  @override
  Future<rust.EnvironmentCapabilities> environmentCapabilities() async =>
      throw UnsupportedError('StubTerminalService.environmentCapabilities');

  @override
  Future<rust.TerminalCheck> check(String commandLine) async =>
      throw UnsupportedError('StubTerminalService.check');

  @override
  Future<rust.TerminalRunResult> run(
    String commandLine, {
    required bool confirmed,
  }) async =>
      throw UnsupportedError('StubTerminalService.run');

  @override
  Future<int> shellOpen({required bool confirmed}) async =>
      throw UnsupportedError('StubTerminalService.shellOpen');

  @override
  Future<rust.TerminalRunResult> shellRun(
    int shellId,
    String commandLine, {
    required bool confirmed,
  }) async =>
      throw UnsupportedError('StubTerminalService.shellRun');

  @override
  Future<void> shellClose(int shellId) async =>
      throw UnsupportedError('StubTerminalService.shellClose');

  @override
  void dispose() {
    for (final c in _outputs.values) {
      c.close();
    }
    _outputs.clear();
    _controller.close();
  }
}
