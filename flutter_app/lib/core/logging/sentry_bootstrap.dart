import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../app_log.dart';
import 'sentry_log_sink.dart';

/// Reads DSN from compile-time define:
/// `flutter run --dart-define=SENTRY_DSN=https://...@...`
///
/// Empty DSN → Sentry is skipped (local/dev default).
const String kSentryDsn = String.fromEnvironment('SENTRY_DSN', defaultValue: '');

/// Environment label: `SENTRY_ENVIRONMENT` or fallback to release/debug.
const String kSentryEnvironment = String.fromEnvironment(
  'SENTRY_ENVIRONMENT',
  defaultValue: '',
);

/// Optional release name, e.g. `mekanzeka@1.2.3+45`.
const String kSentryRelease = String.fromEnvironment(
  'SENTRY_RELEASE',
  defaultValue: '',
);

bool get isSentryConfigured => kSentryDsn.isNotEmpty;

/// Initializes Sentry when [kSentryDsn] is non-empty, then attaches [SentryLogSink].
///
/// Call **after** [AppLog.install] and **before** `runApp`.
/// Returns whether Sentry was started.
Future<bool> bootstrapSentry() async {
  if (!isSentryConfigured) {
    AppLog.info('Sentry disabled (no SENTRY_DSN dart-define)');
    return false;
  }

  final environment = kSentryEnvironment.isNotEmpty
      ? kSentryEnvironment
      : (kReleaseMode ? 'production' : 'debug');

  await SentryFlutter.init(
    (options) {
      options.dsn = kSentryDsn;
      options.environment = environment;
      if (kSentryRelease.isNotEmpty) {
        options.release = kSentryRelease;
      }
      // Keep mobile quota low; raise when you add performance monitoring.
      options.tracesSampleRate = kReleaseMode ? 0.15 : 0.0;
      options.sendDefaultPii = false;
      options.enableAutoSessionTracking = true;
      options.attachStacktrace = true;
      // Filter noisy framework asserts in debug if needed later via beforeSend.
    },
  );

  AppLog.addSink(SentryLogSink());
  AppLog.setTag('sentry', 'on');
  AppLog.setTag('environment', environment);
  AppLog.info('Sentry initialized ($environment)');
  return true;
}
