import 'package:mekanzeka_app/application/services/frb_terminal_service.dart';
import 'package:mekanzeka_app/src/rust/api/mekanzeka.dart' as rust;
import 'package:flutter_test/flutter_test.dart';

/// Shell köprü katmanı (Rust gerekmez): onay bayrağı ve kimlik yönetimi.
void main() {
  late List<String> calls;

  FrbTerminalService build({bool failClose = false}) {
    calls = [];
    return FrbTerminalService(
      shellOpenFn: ({required confirmed}) async {
        calls.add('open:$confirmed');
        if (!confirmed) throw 'onay gerekli';
        return 7;
      },
      shellRunFn: (id, line, {required confirmed}) async {
        calls.add('run:$id:$line:$confirmed');
        return const rust.TerminalRunResult(
            success: true, output: 'ok', truncated: false);
      },
      shellCloseFn: (id) async {
        calls.add('close:$id');
        if (failClose) throw 'kapanmadı';
      },
    );
  }

  test('open without confirmation surfaces the Rust error', () async {
    final svc = build();
    await expectLater(svc.shellOpen(confirmed: false), throwsA(isA<String>()));
  });

  test('open → run → close passes id and confirmed flag through', () async {
    final svc = build();
    final id = await svc.shellOpen(confirmed: true);
    expect(id, 7);
    final r = await svc.shellRun(id, 'ls', confirmed: false);
    expect(r.output, 'ok');
    await svc.shellClose(id);
    expect(calls, ['open:true', 'run:7:ls:false', 'close:7']);
  });

  test('dispose closes shells that are still open', () async {
    final svc = build();
    await svc.shellOpen(confirmed: true);
    svc.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(calls, contains('close:7'));
  });

  test('failed close still forgets the shell (no double close on dispose)',
      () async {
    final svc = build(failClose: true);
    final id = await svc.shellOpen(confirmed: true);
    await expectLater(svc.shellClose(id), throwsA(isA<String>()));
    calls.clear();
    svc.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(calls, isEmpty);
  });
}
