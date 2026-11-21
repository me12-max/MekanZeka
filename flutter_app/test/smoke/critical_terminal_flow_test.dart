import 'package:mekanzeka_app/application/services/frb_terminal_service.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;
import 'package:flutter_test/flutter_test.dart';

/// Critical path stories for terminal policy (no FRB / no device).
///
/// Complements [terminal_policy_test.dart] with narrative end-to-end cases.
void main() {
  FrbTerminalService build({
    required String Function() verdict,
    required List<({String line, bool confirmed})> runs,
  }) {
    return FrbTerminalService(
      checkFn: (line) async => rust.TerminalCheck(
        verdict: verdict(),
        reason: 'test',
        argv: [line],
      ),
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

  test('story: risky command requires confirm then runs once', () async {
    final runs = <({String line, bool confirmed})>[];
    var verdict = 'ask';
    final svc = build(verdict: () => verdict, runs: runs);
    final id = await svc.createSession();

    await svc.runCommand(id, 'rm -rf /tmp/x');
    expect(runs, isEmpty);
    expect(svc.bufferOf(id), contains('Onay gerekli'));

    await svc.runCommand(id, 'confirm rm -rf /tmp/x');
    expect(runs, [(line: 'rm -rf /tmp/x', confirmed: true)]);

    await svc.runCommand(id, 'confirm rm -rf /tmp/x');
    expect(runs.length, 1);

    svc.dispose();
  });

  test('story: UI decline never executes', () async {
    final runs = <({String line, bool confirmed})>[];
    final svc = build(verdict: () => 'ask', runs: runs);
    svc.confirmHandler = (argv, reason) async => false;
    final id = await svc.createSession();
    await svc.runCommand(id, 'rm -rf /data');
    expect(runs, isEmpty);
    expect(svc.bufferOf(id), contains('onaylanmadı'));
    svc.dispose();
  });

  test('story: deny policy is absolute', () async {
    final runs = <({String line, bool confirmed})>[];
    final svc = build(verdict: () => 'deny', runs: runs);
    final id = await svc.createSession();
    await svc.runCommand(id, 'sudo reboot');
    await svc.runCommand(id, 'confirm sudo reboot');
    expect(runs, isEmpty);
    expect(svc.bufferOf(id), contains('Denied'));
    svc.dispose();
  });
}
