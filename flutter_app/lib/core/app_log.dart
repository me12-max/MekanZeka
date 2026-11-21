import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'dart:developer' as dev;

/// Log severity. Maps to `dart:developer` levels when using [ConsoleLogSink].
enum LogLevel {
  fine(500),
  info(800),
  warn(900),
  error(1000);

  const LogLevel(this.developerLevel);
  final int developerLevel;
}

/// One structured log event.
@immutable
class LogEvent {
  const LogEvent({
    required this.level,
    required this.message,
    required this.timestamp,
    this.error,
    this.stackTrace,
    this.tags = const {},
  });

  final LogLevel level;
  final String message;
  final DateTime timestamp;
  final Object? error;
  final StackTrace? stackTrace;
  final Map<String, String> tags;
}

/// Pluggable destination for [AppLog].
abstract class AppLogSink {
  void write(LogEvent event);

  /// Optional flush (network sinks).
  Future<void> flush() async {}
}

/// Default sink: DevTools / logcat via `dart:developer`.
class ConsoleLogSink implements AppLogSink {
  const ConsoleLogSink({this.name = 'mekanzeka'});

  final String name;

  @override
  void write(LogEvent event) {
    dev.log(
      event.message,
      name: name,
      level: event.level.developerLevel,
      error: event.error,
      stackTrace: event.stackTrace,
    );
  }

  @override
  Future<void> flush() async {}
}

/// In-memory ring buffer for debug panels / support exports.
class MemoryLogSink implements AppLogSink {
  MemoryLogSink({this.capacity = 200});

  final int capacity;
  final ListQueue<LogEvent> _events = ListQueue<LogEvent>();

  List<LogEvent> get events => List.unmodifiable(_events);

  @override
  void write(LogEvent event) {
    _events.addLast(event);
    while (_events.length > capacity) {
      _events.removeFirst();
    }
  }

  void clear() => _events.clear();

  @override
  Future<void> flush() async {}
}

/// Fan-out to multiple sinks.
class MultiLogSink implements AppLogSink {
  MultiLogSink(this.sinks);

  final List<AppLogSink> sinks;

  @override
  void write(LogEvent event) {
    for (final s in sinks) {
      try {
        s.write(event);
      } catch (e, st) {
        dev.log(
          'AppLog sink failed: $e',
          name: 'mekanzeka',
          level: 1000,
          error: e,
          stackTrace: st,
        );
      }
    }
  }

  @override
  Future<void> flush() async {
    for (final s in sinks) {
      await s.flush();
    }
  }
}

/// Application logging facade.
///
/// Call [AppLog.install] once from `main` before `runApp`.
/// Attach remote sinks (Sentry, Crashlytics) via [AppLog.addSink] without
/// changing call sites.
abstract final class AppLog {
  /// Active sink (replaceable for tests).
  static AppLogSink sink = const ConsoleLogSink();
  static final Map<String, String> _tags = {};
  static final ListQueue<String> _breadcrumbs = ListQueue<String>();
  static const int _breadcrumbLimit = 40;
  static bool _installed = false;

  static void addSink(AppLogSink extra) {
    final current = AppLog.sink;
    if (current is MultiLogSink) {
      current.sinks.add(extra);
    } else {
      AppLog.sink = MultiLogSink([current, extra]);
    }
  }

  /// Global tags attached to every event (version, env, user id hash…).
  static void setTag(String key, String value) => _tags[key] = value;

  static void clearTag(String key) => _tags.remove(key);

  /// Short trail for crash reports (UI actions, navigation).
  static void breadcrumb(String message) {
    _breadcrumbs.addLast('${DateTime.now().toIso8601String()} $message');
    while (_breadcrumbs.length > _breadcrumbLimit) {
      _breadcrumbs.removeFirst();
    }
  }

  static List<String> get breadcrumbs => List.unmodifiable(_breadcrumbs);

  static void fine(String message, [Object? error, StackTrace? stack]) =>
      _emit(LogLevel.fine, message, error, stack);

  static void info(String message, [Object? error, StackTrace? stack]) =>
      _emit(LogLevel.info, message, error, stack);

  static void warn(String message, [Object? error, StackTrace? stack]) =>
      _emit(LogLevel.warn, message, error, stack);

  static void error(String message, [Object? error, StackTrace? stack]) =>
      _emit(LogLevel.error, message, error, stack);

  static final RegExp _secretPattern = RegExp(
    r'(api[_\-]?key|token|secret|password|authorization)\s*[:=]\s*[^\s,;]+',
    caseSensitive: false,
  );

  /// Best-effort scrub of common secret assignments in log text.
  static String redact(String message) =>
      message.replaceAllMapped(_secretPattern, (m) => '${m.group(1)}=***');

  static void _emit(
    LogLevel level,
    String message,
    Object? error,
    StackTrace? stack,
  ) {
    final event = LogEvent(
      level: level,
      message: redact(message),
      timestamp: DateTime.now().toUtc(),
      error: error,
      stackTrace: stack,
      tags: Map.unmodifiable(_tags),
    );
    AppLog.sink.write(event);
  }

  /// Install Flutter framework + platform error hooks.
  ///
  /// Safe to call once. Does not remove [FlutterError.presentError] presentation.
  static void install({
    AppLogSink? sink,
    bool memoryBuffer = true,
    int memoryCapacity = 200,
  }) {
    if (_installed) return;
    _installed = true;

    final sinks = <AppLogSink>[const ConsoleLogSink()];
    if (memoryBuffer) {
      sinks.add(MemoryLogSink(capacity: memoryCapacity));
    }
    if (sink != null) {
      sinks.add(sink);
    }
    AppLog.sink = sinks.length == 1 ? sinks.first : MultiLogSink(sinks);

    final previous = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      error(
        details.exceptionAsString(),
        details.exception,
        details.stack,
      );
      if (previous != null) {
        previous(details);
      } else {
        FlutterError.presentError(details);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      AppLog.error('Uncaught platform/async error', error, stack);
      // In release, mark as handled so the process is not forced down.
      return kReleaseMode;
    };
  }

  static Future<void> flush() => AppLog.sink.flush();
}
