# Sentry + GitHub Actions

Sentry is **opt-in**. Without `SENTRY_DSN`, `bootstrapSentry()` is a no-op.

## Repository secret

GitHub → Settings → Secrets and variables → Actions:

| Name | Value |
|------|--------|
| `SENTRY_DSN` | `https://…@….ingest.sentry.io/…` |
| `SENTRY_ENVIRONMENT` | optional, e.g. `production` |

## Analyze / test job

No DSN needed (Sentry stays off).

## Release / APK job example

```yaml
- name: Build release APK
  working-directory: flutter_app
  env:
    SENTRY_DSN: ${{ secrets.SENTRY_DSN }}
    SENTRY_ENVIRONMENT: ${{ secrets.SENTRY_ENVIRONMENT || 'production' }}
  run: |
    flutter build apk --release \
      --dart-define=SENTRY_DSN="$SENTRY_DSN" \
      --dart-define=SENTRY_ENVIRONMENT="${SENTRY_ENVIRONMENT:-production}" \
      --dart-define=SENTRY_RELEASE="mekanzeka@${{ github.sha }}"
```

Never commit the DSN. Local:

```bash
flutter run --dart-define=SENTRY_DSN=https://...
```

See also `docs/LOGGING.md`.
