import 'dart:async';

import 'package:mekanzeka_app/core/lifecycle_poller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const interval = Duration(seconds: 1);

  testWidgets('ticks immediately, then every interval, until stopped',
      (tester) async {
    var calls = 0;
    final p = LifecyclePoller(interval: interval, onTick: () async => calls++);
    p.start();
    await tester.pump();
    expect(calls, 1);
    await tester.pump(interval);
    expect(calls, 2);
    await tester.pump(interval);
    expect(calls, 3);
    p.stop();
    await tester.pump(interval * 3);
    expect(calls, 3);
  });

  testWidgets('never runs two ticks at the same time', (tester) async {
    var calls = 0;
    var concurrent = 0;
    var maxConcurrent = 0;
    final gate = Completer<void>();
    final p = LifecyclePoller(
      interval: interval,
      onTick: () async {
        calls++;
        concurrent++;
        if (concurrent > maxConcurrent) maxConcurrent = concurrent;
        if (calls == 1) await gate.future;
        concurrent--;
      },
    );
    p.start();
    await tester.pump(interval * 5); // first tick still blocked
    expect(calls, 1);
    gate.complete();
    await tester.pump();
    await tester.pump(interval);
    expect(calls, 2);
    expect(maxConcurrent, 1);
    p.stop();
  });

  testWidgets('pauses in background and resumes with an immediate tick',
      (tester) async {
    var calls = 0;
    final p = LifecyclePoller(interval: interval, onTick: () async => calls++);
    p.start();
    await tester.pump();
    expect(calls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(interval * 5);
    expect(calls, 1, reason: 'no polling while backgrounded');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, 2, reason: 'immediate refresh on resume');
    p.stop();
  });

  testWidgets('a tick finishing in background does not re-arm the timer',
      (tester) async {
    var calls = 0;
    final gate = Completer<void>();
    final p = LifecyclePoller(
      interval: interval,
      onTick: () async {
        calls++;
        if (calls == 1) await gate.future;
      },
    );
    p.start();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    gate.complete(); // in-flight tick ends while paused
    await tester.pump(interval * 5);
    expect(calls, 1);
    p.stop();
  });
}
