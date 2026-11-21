import 'package:flutter_test/flutter_test.dart';
import 'package:mekanzeka_app/core/app_log.dart';

void main() {
  late MemoryLogSink memory;

  setUp(() {
    memory = MemoryLogSink(capacity: 5);
    AppLog.sink = memory;
  });

  test('levels are recorded in memory sink', () {
    AppLog.fine('f');
    AppLog.info('i');
    AppLog.warn('w');
    AppLog.error('e', StateError('x'), StackTrace.current);
    expect(memory.events.length, 4);
    expect(memory.events.map((e) => e.level).toList(), [
      LogLevel.fine,
      LogLevel.info,
      LogLevel.warn,
      LogLevel.error,
    ]);
    expect(memory.events.last.error, isA<StateError>());
    expect(memory.events.last.stackTrace, isNotNull);
  });

  test('ring buffer drops oldest events', () {
    for (var i = 0; i < 8; i++) {
      AppLog.info('n$i');
    }
    expect(memory.events.length, 5);
    expect(memory.events.first.message, 'n3');
    expect(memory.events.last.message, 'n7');
  });

  test('tags attach to subsequent events', () {
    AppLog.setTag('env', 'test');
    AppLog.info('tagged');
    expect(memory.events.single.tags['env'], 'test');
    AppLog.clearTag('env');
  });

  test('breadcrumbs keep a bounded trail', () {
    for (var i = 0; i < 50; i++) {
      AppLog.breadcrumb('b$i');
    }
    expect(AppLog.breadcrumbs.length, lessThanOrEqualTo(40));
    expect(AppLog.breadcrumbs.last, contains('b49'));
  });

  test('MultiLogSink fans out', () {
    final a = MemoryLogSink();
    final b = MemoryLogSink();
    AppLog.sink = MultiLogSink([a, b]);
    AppLog.warn('both');
    expect(a.events.single.message, 'both');
    expect(b.events.single.message, 'both');
  });
}
