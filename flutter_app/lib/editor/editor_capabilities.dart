import 'package:flutter/foundation.dart';

/// Form factor used to resolve editor capabilities.
///
/// Mirrors workbench layout modes by name (`mobile`, `tablet`, `workbench`,
/// `wideWorkbench`) so the UI layer can pass [layoutMode.name] without this
/// module importing `ui/`.
enum EditorFormFactor {
  mobile,
  tablet,
  workbench,
  wideWorkbench,
}

/// Explicit, testable feature set for the code editor.
///
/// Pure domain object under `lib/editor/` — must not import `ui/`, `features/`,
/// `application/`, or `screens/`.
///
/// Computed from form factor + platform. Widgets and commands consult this
/// object instead of scattering `kIsWeb` / `Platform.isAndroid` checks.
@immutable
class EditorCapabilities {
  const EditorCapabilities({
    required this.multiCursor,
    required this.richFind,
    required this.showLineNumbersDefault,
    required this.wordWrapDefault,
    required this.density,
    required this.compactChrome,
    required this.keyboardPowerUser,
    required this.minTouchTarget,
  });

  /// Alt+↑/↓ multi-cursor and multi-insert.
  final bool multiCursor;

  /// Regex / whole-word / replace-all affordances (desktop-grade find panel).
  final bool richFind;

  final bool showLineNumbersDefault;
  final bool wordWrapDefault;

  /// Density token name: `comfortable` | `standard` | `compact` | `ultraCompact`.
  final String density;

  /// Smaller gutters, tighter tab strip, reduced padding.
  final bool compactChrome;

  /// Full Ctrl/Cmd shortcut set expected to be usable.
  final bool keyboardPowerUser;

  final double minTouchTarget;

  /// Resolve capabilities for the current form factor.
  ///
  /// [formFactor] may be an [EditorFormFactor] or a name string matching
  /// `AetherLayoutMode.name` / [EditorFormFactor.name].
  factory EditorCapabilities.resolve({
    required Object formFactor,
    TargetPlatform? platform,
  }) {
    final mode = _parseFormFactor(formFactor);
    final p = platform ?? defaultTargetPlatform;
    final isTouchPrimary = p == TargetPlatform.android ||
        p == TargetPlatform.iOS ||
        mode == EditorFormFactor.mobile;

    final isDesktopLike = !isTouchPrimary &&
        (mode == EditorFormFactor.workbench ||
            mode == EditorFormFactor.wideWorkbench ||
            mode == EditorFormFactor.tablet);

    return EditorCapabilities(
      multiCursor: isDesktopLike,
      richFind: isDesktopLike || mode == EditorFormFactor.tablet,
      showLineNumbersDefault: true, // her cihazda açık; Ayarlar'dan kapatılır
      wordWrapDefault: mode == EditorFormFactor.mobile,
      density: mode == EditorFormFactor.mobile ? 'comfortable' : 'standard',
      compactChrome: mode == EditorFormFactor.workbench ||
          mode == EditorFormFactor.wideWorkbench,
      keyboardPowerUser: isDesktopLike,
      minTouchTarget: isTouchPrimary ? 48.0 : 36.0,
    );
  }

  static EditorFormFactor _parseFormFactor(Object value) {
    if (value is EditorFormFactor) return value;
    final name = value.toString().split('.').last;
    return EditorFormFactor.values.firstWhere(
      (e) => e.name == name,
      orElse: () => EditorFormFactor.workbench,
    );
  }

  /// Headless / test default (desktop-like).
  static const EditorCapabilities desktop = EditorCapabilities(
    multiCursor: true,
    richFind: true,
    showLineNumbersDefault: true,
    wordWrapDefault: false,
    density: 'standard',
    compactChrome: true,
    keyboardPowerUser: true,
    minTouchTarget: 36,
  );

  /// Mobile / touch default.
  static const EditorCapabilities mobile = EditorCapabilities(
    multiCursor: false,
    richFind: false,
    showLineNumbersDefault: true,
    wordWrapDefault: true,
    density: 'comfortable',
    compactChrome: false,
    keyboardPowerUser: false,
    minTouchTarget: 48,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EditorCapabilities &&
          multiCursor == other.multiCursor &&
          richFind == other.richFind &&
          showLineNumbersDefault == other.showLineNumbersDefault &&
          wordWrapDefault == other.wordWrapDefault &&
          density == other.density &&
          compactChrome == other.compactChrome &&
          keyboardPowerUser == other.keyboardPowerUser &&
          minTouchTarget == other.minTouchTarget;

  @override
  int get hashCode => Object.hash(
        multiCursor,
        richFind,
        showLineNumbersDefault,
        wordWrapDefault,
        density,
        compactChrome,
        keyboardPowerUser,
        minTouchTarget,
      );
}
