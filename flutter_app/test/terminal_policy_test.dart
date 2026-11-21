import 'package:mekanzeka_app/application/services/frb_terminal_service.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;
import 'package:flutter_test/flutter_test.dart';

/// Gerçek [FrbTerminalService] politika kapısı testi (Rust köprüsü gerekmez).
void main() {
  late List<({String line, bool confirmed})> runs;
  late String verdict;

  FrbTerminalService build() {
    runs = [];
    return FrbTerminalService(
      checkFn: (line) async =>
          rust.TerminalCheck(verdict: verdict, reason: 'test', argv: [line]),
      runFn: (line, {required confirmed}) async {
        runs.add((line: line, confirmed: confirmed));
        return const rust.TerminalRunResult(
          success: true,
          output: 'ok',
          truncated: false,
        );
      },
    );
  }

  Future<(FrbTerminalService, String)> session() async {
    final svc = build();
    final id = await svc.createSession();
    return (svc, id);
  }

  test('ask verdict is NOT executed without confirmation', () async {
    verdict = 'ask';
    final (svc, id) = await session();
    await svc.runCommand(id, 'rm -rf x');
    expect(runs, isEmpty);
    expect(svc.bufferOf(id), contains('Onay gerekli'));
  });

  test('confirm without a prior prompt is NOT honoured', () async {
    verdict = 'ask';
    final (svc, id) = await session();
    await svc.runCommand(id, 'confirm rm -rf x');
    expect(runs, isEmpty);
    expect(svc.bufferOf(id), contains('Onay gerekli'));
  });

  test('confirm for a different command is NOT honoured', () async {
    verdict = 'ask';
    final (svc, id) = await session();
    await svc.runCommand(id, 'rm -rf x');
    await svc.runCommand(id, 'confirm rm -rf y');
    expect(runs, isEmpty);
  });

  test('prompt then exact confirm runs with confirmed:true once', () async {
    verdict = 'ask';
    final (svc, id) = await session();
    await svc.runCommand(id, 'rm -rf x');
    await svc.runCommand(id, 'confirm rm -rf x');
    expect(runs, [(line: 'rm -rf x', confirmed: true)]);
    // Confirmation is single-use.
    await svc.runCommand(id, 'confirm rm -rf x');
    expect(runs.length, 1);
  });

  test('deny verdict never runs, even with confirm', () async {
    verdict = 'deny';
    final (svc, id) = await session();
    await svc.runCommand(id, 'sudo x');
    await svc.runCommand(id, 'confirm sudo x');
    expect(runs, isEmpty);
    expect(svc.bufferOf(id), contains('Denied'));
  });

  test('allow verdict runs with confirmed:false', () async {
    verdict = 'allow';
    final (svc, id) = await session();
    await svc.runCommand(id, 'ls');
    await svc.runCommand(id, 'confirm ls');
    expect(runs.map((r) => r.confirmed), [false, false]);
  });

  test('UI handler approved → runs once with confirmed:true', () async {
    verdict = 'ask';
    final (svc, id) = await session();
    svc.confirmHandler = (argv, reason) async => true;
    await svc.runCommand(id, 'rm -rf x');
    expect(runs, [(line: 'rm -rf x', confirmed: true)]);
  });

  test('UI handler declined → never runs', () async {
    verdict = 'ask';
    final (svc, id) = await session();
    svc.confirmHandler = (argv, reason) async => false;
    await svc.runCommand(id, 'rm -rf x');
    expect(runs, isEmpty);
    expect(svc.bufferOf(id), contains('onaylanmadı'));
  });

  test('UI handler is not consulted for allow / deny', () async {
    var asked = 0;
    final (svc, id) = await session();
    svc.confirmHandler = (argv, reason) async {
      asked++;
      return true;
    };
    verdict = 'allow';
    await svc.runCommand(id, 'ls');
    verdict = 'deny';
    await svc.runCommand(id, 'sudo x');
    expect(asked, 0);
    expect(runs.map((r) => r.line), ['ls']);
  });
}
