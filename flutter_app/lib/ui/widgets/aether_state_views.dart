import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../design/aether_theme.dart';

/// Full-page (or fill) loading indicator used while async data is fetched.
class AetherLoadingView extends StatelessWidget {
  const AetherLoadingView({
    super.key,
    this.message,
  });

  final String? message;

  @override
  Widget build(BuildContext context) {
    final tokens = AetherThemeTokens.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: tokens.accent,
            ),
          ),
          if (message != null && message!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              message!,
              style: TextStyle(
                fontSize: 13,
                color: tokens.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// Empty-state placeholder (no data, no selection, filtered-out list, …).
class AetherEmptyView extends StatelessWidget {
  const AetherEmptyView({
    super.key,
    this.title,
    this.message,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.action,
  });

  final String? title;
  final String? message;
  final IconData? icon;

  /// Label for the primary action button (used with [onAction]).
  final String? actionLabel;

  /// Called when the primary action button is pressed.
  final VoidCallback? onAction;

  /// Custom action widget; takes precedence over [actionLabel]/[onAction].
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = AetherThemeTokens.of(context);
    final Widget? resolvedAction = action ??
        (onAction != null
            ? TextButton(
                onPressed: onAction,
                child: Text(actionLabel ?? context.l10n.retry),
              )
            : null);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon ?? Icons.inbox_outlined,
              size: 48,
              color: tokens.textTertiary,
            ),
            if (title != null && title!.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                title!,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (message != null && message!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                message!,
                style: TextStyle(
                  fontSize: 13,
                  color: tokens.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (resolvedAction != null) ...[
              const SizedBox(height: 20),
              resolvedAction,
            ],
          ],
        ),
      ),
    );
  }
}

/// Full-page error state with optional retry.
class AetherErrorView extends StatelessWidget {
  const AetherErrorView({
    super.key,
    this.title,
    this.message,
    this.onRetry,
    this.retryLabel,
    this.actionLabel,
    this.onAction,
  });

  final String? title;
  final String? message;
  final VoidCallback? onRetry;
  final String? retryLabel;

  /// Aliases used by some call sites (same as [retryLabel] / [onRetry]).
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = AetherThemeTokens.of(context);
    final VoidCallback? retry = onRetry ?? onAction;
    final String label = retryLabel ?? actionLabel ?? context.l10n.retry;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final errorColor = isLight ? AetherLightStatus.danger : AetherStatus.danger;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: errorColor,
            ),
            const SizedBox(height: 16),
            Text(
              title ?? context.l10n.somethingWentWrong,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            if (message != null && message!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                message!,
                style: TextStyle(
                  fontSize: 13,
                  color: tokens.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (retry != null) ...[
              const SizedBox(height: 20),
              TextButton.icon(
                onPressed: retry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(label),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
