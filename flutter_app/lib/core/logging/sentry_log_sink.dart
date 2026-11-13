import 'package:sentry_flutter/sentry_flutter.dart';

import '../app_log.dart';

/// Forwards [AppLog] events to Sentry (exceptions + breadcrumbs).
///
/// Register after [SentryFlutter.init]:
/// ```dart
/// AppLog.addSink(SentryLogSink());
/// ```
class SentryLogSink implements AppLogSink {
  SentryLogSink({
    this.captureWarningsAsMessage = false,
  });

  /// When true, [LogLevel.warn] is sent as a Sentry message (can be noisy).
  final bool captureWarningsAsMessage;

  @override
  void write(LogEvent event) {
    switch (event.level) {
      case LogLevel.error:
        if (event.error != null) {
          Sentry.captureException(
            event.error,
            stackTrace: event.stackTrace,
            hint: Hint.withMap({'message': event.message}),
          );
        } else {
          Sentry.captureMessage(
            event.message,
            level: SentryLevel.error,
          );
        }
        break;
      case LogLevel.warn:
        Sentry.addBreadcrumb(
          Breadcrumb(
            message: event.message,
            level: SentryLevel.warning,
            timestamp: event.timestamp,
            data: event.error != null ? {'error': event.error.toString()} : null,
          ),
        );
        if (captureWarningsAsMessage) {
          Sentry.captureMessage(event.message, level: SentryLevel.warning);
        }
        break;
      case LogLevel.info:
        Sentry.addBreadcrumb(
          Breadcrumb(
            message: event.message,
            level: SentryLevel.info,
            timestamp: event.timestamp,
          ),
        );
        break;
      case LogLevel.fine:
        // Skip fine by default — too noisy for Sentry quotas.
        break;
    }

    for (final e in event.tags.entries) {
      Sentry.configureScope((scope) {
        scope.setTag(e.key, e.value);
      });
    }
  }

  @override
  Future<void> flush() async {
    await Sentry.close();
  }
}
