import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../design/aether_theme.dart';

/// Controller + listenable for recoverable load failures.
///
/// ```dart
/// final _loadError = LoadErrorBanner();
///
/// @override
/// void initState() {
///   super.initState();
///   // often called from build/didChangeDependencies with context:
///   // _loadError.attach(context);
/// }
///
/// @override
/// void dispose() {
///   _loadError.dispose();
///   super.dispose();
/// }
///
/// _loadError.clear();
/// _loadError.report(error, onRetry: _reload);
///
/// // in build — either:
/// //   LoadErrorBannerView(banner: _loadError)
/// // or the banner paints itself when attached:
/// //   _loadError  // if embedded via AnimatedBuilder host
/// ```
class LoadErrorBanner extends ChangeNotifier {
  LoadErrorBanner();

  String? _message;
  Object? _error;
  StackTrace? _stackTrace;
  VoidCallback? _onRetry;
  VoidCallback? _boundListener;
  Element? _element;

  String? get message => _message;
  Object? get error => _error;
  StackTrace? get stackTrace => _stackTrace;
  VoidCallback? get onRetry => _onRetry;
  bool get hasError => _message != null;

  /// Bind to a [BuildContext] so [notifyListeners] rebuilds that element.
  ///
  /// Call from `build` / `didChangeDependencies` (context is required).
  /// Safe to call repeatedly; re-binds if the element changes.
  void attach(BuildContext context) {
    final element = context as Element;
    if (identical(_element, element)) return;

    if (_boundListener != null) {
      removeListener(_boundListener!);
      _boundListener = null;
    }
    _element = element;
    _boundListener = () {
      final el = _element;
      if (el != null && el.mounted) {
        el.markNeedsBuild();
      }
    };
    addListener(_boundListener!);
  }

  /// Record a failure. Optional [onRetry] is shown on the banner action.
  void report(
    Object error, {
    StackTrace? stackTrace,
    VoidCallback? onRetry,
  }) {
    _error = error;
    _stackTrace = stackTrace;
    _onRetry = onRetry;
    _message = _stringify(error);
    notifyListeners();
  }

  /// Clear the current error (e.g. after a successful reload).
  void clear() {
    if (_message == null && _error == null) return;
    _message = null;
    _error = null;
    _stackTrace = null;
    _onRetry = null;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_boundListener != null) {
      removeListener(_boundListener!);
      _boundListener = null;
    }
    _element = null;
    super.dispose();
  }

  static String _stringify(Object error) {
    final s = error.toString();
    if (s.startsWith('Exception: ')) return s.substring(11);
    if (s.startsWith('Error: ')) return s.substring(7);
    return s;
  }
}

/// Visual banner bound to a [LoadErrorBanner] controller.
class LoadErrorBannerView extends StatelessWidget {
  const LoadErrorBannerView({
    super.key,
    required this.banner,
    this.onRetry,
    this.onDismiss,
  });

  final LoadErrorBanner banner;
  final VoidCallback? onRetry;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: banner,
      builder: (context, _) {
        final message = banner.message;
        if (message == null) return const SizedBox.shrink();
        return _LoadErrorBannerBody(
          message: message,
          onRetry: onRetry ?? banner.onRetry,
          onDismiss: onDismiss ?? banner.clear,
        );
      },
    );
  }
}

class _LoadErrorBannerBody extends StatelessWidget {
  const _LoadErrorBannerBody({
    required this.message,
    this.onRetry,
    this.onDismiss,
  });

  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = AetherThemeTokens.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    return Material(
      color: errorColor.withOpacity(0.12),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: errorColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontSize: 13,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              if (onRetry != null)
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(context.l10n.retry),
                ),
              if (onDismiss != null)
                IconButton(
                  onPressed: onDismiss,
                  icon: Icon(Icons.close, size: 16, color: tokens.textSecondary),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
