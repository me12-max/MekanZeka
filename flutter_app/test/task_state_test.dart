import 'package:mekanzeka_app/features/tasks/domain/task_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every Rust TaskState is either active or terminal', () {
    // src/task/task.rs :: TaskState
    const rustStates = [
      'Created',
      'Persisted',
      'Queued',
      'Scheduled',
      'Executing',
      'Completed',
      'Failed',
      'Cancelled',
      'Retrying',
    ];
    for (final s in rustStates) {
      expect(
        kActiveTaskStates.contains(s) != kTerminalTaskStates.contains(s),
        isTrue,
        reason: '$s must be in exactly one of active / terminal',
      );
    }
  });

  test('only unfinished tasks are cancellable', () {
    for (final s in ['Created', 'Persisted', 'Queued', 'Scheduled', 'Executing', 'Retrying']) {
      expect(isTaskCancellable(s), isTrue, reason: s);
    }
    for (final s in ['Completed', 'Failed', 'Cancelled', 'Unknown']) {
      expect(isTaskCancellable(s), isFalse, reason: s);
    }
  });
}
