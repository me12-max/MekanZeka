# MekanZeka logging + Sentry

## Facade

`lib/core/app_log.dart` — **AppLog**

```dart
AppLog.fine('expected / soft');
AppLog.info('notable');
AppLog.warn('degraded', error, stack);
AppLog.error('user-impacting', error, stack);
AppLog.breadcrumb('Opened Settings');
```

## Install (main)

```dart
WidgetsFlutterBinding.ensureInitialized();
AppLog.install();
AppLog.setTag('app', 'mekanzeka');
AppLog.setTag('mode', kReleaseMode ? 'release' : 'debug');
await bootstrapSentry(); // no-op without SENTRY_DSN
```

## Sentry

### 1. Dependency

```yaml
dependencies:
  sentry_flutter: ^8.14.0
```

### 2. DSN (never commit secrets)

```bash
flutter run --dart-define=SENTRY_DSN=https://<key>@o<org>.ingest.sentry.io/<project>
# optional:
# --dart-define=SENTRY_ENVIRONMENT=staging
# --dart-define=SENTRY_RELEASE=mekanzeka@1.0.0+1
```

CI / release builds: inject the same defines in the workflow.

Empty `SENTRY_DSN` → Sentry stays off; console + memory sinks still work.

### 3. Files

| File | Role |
|------|------|
| `core/logging/sentry_bootstrap.dart` | `SentryFlutter.init` + attach sink |
| `core/logging/sentry_log_sink.dart` | Map AppLog → Sentry |

### Behaviour

- **error** → `captureException` / `captureMessage`
- **warn / info** → breadcrumbs
- **fine** → not sent (quota)
- Tags from `AppLog.setTag` applied on scope

## Other sinks

| Sink | Role |
|------|------|
| `ConsoleLogSink` | DevTools / logcat |
| `MemoryLogSink` | Last N events in process |
| `MultiLogSink` | Fan-out |

## Conventions

- Prefer `AppLog` over `debugPrint` / empty `catch`.
- Never log API keys or tokens.
- Use breadcrumbs for user flows when useful.
