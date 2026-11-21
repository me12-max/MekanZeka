import 'package:mekanzeka_app/application/services/task_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StubTaskService tasks;

  setUp(() => tasks = StubTaskService());

  test('submit then list contains task', () async {
    final id = await tasks.submit(entrypoint: 'main.wasm');
    expect(id, startsWith('stub-task-'));
    final list = await tasks.list();
    expect(list, isNotEmpty);
    expect(list.first.taskId, id);
    expect(list.first.state, 'Pending');
  });

  test('getStatus unknown task', () async {
    final s = await tasks.getStatus('missing');
    expect(s.state, 'Unknown');
  });

  test('resubmit creates new id', () async {
    final a = await tasks.submit(entrypoint: 'a');
    final b = await tasks.resubmit(a);
    expect(b, isNot(equals(a)));
    final list = await tasks.list();
    expect(list.length, greaterThanOrEqualTo(2));
  });

  test('recentLogs after submit', () async {
    await tasks.submit(entrypoint: 'x');
    final logs = await tasks.recentLogs();
    expect(logs, isNotEmpty);
  });

  test('cancel marks an active task Cancelled and returns true', () async {
    final id = await tasks.submit(entrypoint: 'a');
    expect(await tasks.cancel(id), isTrue);
    expect((await tasks.getStatus(id)).state, 'Cancelled');
  });

  test('cancel on an already finished task returns false', () async {
    final id = await tasks.submit(entrypoint: 'a');
    await tasks.cancel(id);
    expect(await tasks.cancel(id), isFalse);
  });

  test('cancel on unknown task throws', () async {
    expect(() => tasks.cancel('missing'), throwsStateError);
  });
}
