import 'package:mekanzeka_app/features/tasks/domain/task_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_task_service.dart';

/// Critical path: WASM-backed task submit → fail → retry → cancel.
///
/// Runs without FRB / device. Gate for ship quality #5.
void main() {
  late FakeTaskService tasks;

  setUp(() => tasks = FakeTaskService());

  test('submit → list → status reflects Queued', () async {
    final id = await tasks.submit(
      entrypoint: 'main',
      wasmModuleHash: 'deadbeef',
    );
    final status = await tasks.getStatus(id);
    expect(status.state, 'Queued');
    expect(isTaskCancellable(status.state), isTrue);
    final list = await tasks.list();
    expect(list.any((t) => t.taskId == id), isTrue);
  });

  test('fail → resubmit produces new active task with same meta', () async {
    final id = await tasks.submit(
      entrypoint: 'run',
      wasmModuleHash: 'abc',
      maxRetries: 2,
    );
    tasks.setState(id, 'Executing', attempts: 1);
    tasks.setState(id, 'Failed', attempts: 1);
    expect(isTaskCancellable('Failed'), isFalse);
    expect(kTerminalTaskStates.contains('Failed'), isTrue);

    final retryId = await tasks.resubmit(id);
    expect(retryId, isNot(equals(id)));
    final retry = await tasks.getStatus(retryId);
    expect(retry.state, 'Queued');
    expect(isTaskCancellable(retry.state), isTrue);

    final logs = await tasks.taskLogs(id);
    expect(logs.any((l) => l.message.contains('Failed')), isTrue);
  });

  test('active task cancel succeeds; terminal cancel returns false', () async {
    final id = await tasks.submit(entrypoint: 'x', wasmModuleHash: 'h');
    tasks.setState(id, 'Executing');
    expect(await tasks.cancel(id), isTrue);
    expect((await tasks.getStatus(id)).state, 'Cancelled');
    expect(await tasks.cancel(id), isFalse);
  });

  test('full happy path: queue → execute → complete', () async {
    final id = await tasks.submit(entrypoint: 'main', wasmModuleHash: 'ok');
    tasks.setState(id, 'Executing', attempts: 1);
    tasks.setState(id, 'Completed', attempts: 1);
    expect(kTerminalTaskStates.contains('Completed'), isTrue);
    expect(await tasks.cancel(id), isFalse);
  });

  test('recentLogs captures submit events', () async {
    await tasks.submit(entrypoint: 'a', wasmModuleHash: '1');
    await tasks.submit(entrypoint: 'b', wasmModuleHash: '2');
    final logs = await tasks.recentLogs();
    expect(logs.length, greaterThanOrEqualTo(2));
    expect(logs.first.eventType, 'task_submitted');
  });
}
