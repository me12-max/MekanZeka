import 'package:flutter/material.dart';

import '../foundation/colors.dart';

/// AetherOS Semantic — Surface Hierarchy (DARK — default / backward-compatible)
///
/// Workbench visual structure is defined by surface roles, not elevation.
/// Each role maps to a neutral step so panels separate via contrast + border.
///
/// ```
/// canvas  → deepest workbench background
/// chrome  → activity bar, title bar
/// sidebar → primary / secondary sidebar
/// panel   → bottom panel, side panels
/// editor  → editor group background
/// tab     → tab strip / inactive tab
/// tabActive
/// input   → text fields, search boxes
/// elevated→ floating panels resting on canvas
/// overlay → modal scrim
/// popup   → menus, tooltips, command palette
/// ```
abstract final class AetherSurfaces {
  /// Deepest workbench background (behind everything).
  static const Color canvas = AetherColorPrimitives.neutral0;

  /// Activity bar, title bar, status bar chrome.
  static const Color chrome = AetherColorPrimitives.neutral50;

  /// Primary / secondary sidebar.
  static const Color sidebar = AetherColorPrimitives.neutral100;

  /// Bottom panel, auxiliary panels.
  static const Color panel = AetherColorPrimitives.neutral100;

  /// Editor group background.
  static const Color editor = AetherColorPrimitives.neutral150;

  /// Inactive tab / tab strip.
  static const Color tab = AetherColorPrimitives.neutral100;

  /// Active tab.
  static const Color tabActive = AetherColorPrimitives.neutral200;

  /// Text inputs, search, comboboxes.
  static const Color input = AetherColorPrimitives.neutral200;

  /// Cards / sections inside panels (slightly raised via contrast).
  static const Color elevated = AetherColorPrimitives.neutral250;

  /// Hover wash target (applied as overlay, not a full surface).
  static const Color hover = AetherColorPrimitives.neutral300;

  /// Selected / active row surface.
  static const Color active = AetherColorPrimitives.neutral350;

  /// Floating UI: menus, popovers, command palette body.
  static const Color popup = AetherColorPrimitives.neutral300;

  /// Modal dialog body.
  static const Color dialog = AetherColorPrimitives.neutral250;

  /// Full-screen / modal scrim.
  static final Color overlay =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral0, 0.72);

  /// Tooltip background.
  static const Color tooltip = AetherColorPrimitives.neutral400;
}

/// Light-theme surface hierarchy (plan values).
/// Soft grey canvas + white panels. Use via [AetherThemeTokens] or
/// [buildAetherTheme(brightness: Brightness.light)].
abstract final class AetherLightSurfaces {
  static const Color canvas = AetherColorPrimitives.lightCanvas;
  static const Color chrome = AetherColorPrimitives.lightChrome;
  static const Color sidebar = AetherColorPrimitives.lightSidebar;
  static const Color panel = AetherColorPrimitives.lightPanel;
  static const Color editor = AetherColorPrimitives.lightPanel;
  static const Color tab = AetherColorPrimitives.lightChrome;
  static const Color tabActive = AetherColorPrimitives.lightPanel;
  static const Color input = AetherColorPrimitives.lightInput;
  static const Color elevated = AetherColorPrimitives.lightElevated;
  static const Color hover = AetherColorPrimitives.lightHover;
  static const Color active = AetherColorPrimitives.lightActive;
  static const Color popup = AetherColorPrimitives.lightPanel;
  static const Color dialog = AetherColorPrimitives.lightPanel;
  static final Color overlay =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.lightTextPrimary, 0.40);
  static const Color tooltip = AetherColorPrimitives.lightTextPrimary;
  static const Color border = AetherColorPrimitives.lightBorder;
  static const Color borderStrong = AetherColorPrimitives.lightBorderStrong;
}

/// Text colors on workbench surfaces (DARK).
abstract final class AetherTextColors {
  /// Primary readable text.
  static const Color primary = AetherColorPrimitives.neutral1000;

  /// Secondary / supporting text.
  static final Color secondary =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral1000, 0.70);

  /// Tertiary / placeholder / dim metadata.
  static final Color tertiary =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral1000, 0.45);

  /// Disabled.
  static final Color disabled =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral1000, 0.28);

  /// Accent-colored text (links, active labels).
  static const Color accent = AetherColorPrimitives.accent400;

  /// Inverse (on light accent fills).
  static const Color inverse = AetherColorPrimitives.neutral0;
}

/// Text colors for light theme.
abstract final class AetherLightTextColors {
  static const Color primary = AetherColorPrimitives.lightTextPrimary;
  static const Color secondary = AetherColorPrimitives.lightTextSecondary;
  static const Color tertiary = AetherColorPrimitives.lightTextTertiary;
  static const Color disabled = AetherColorPrimitives.lightTextDisabled;
  static const Color accent = AetherColorPrimitives.accentLight;
  static const Color inverse = AetherColorPrimitives.neutral1000;
}

/// Accent usage — intentional emphasis only (DARK).
abstract final class AetherAccent {
  /// Primary accent (focus, active item, agent activity, key action).
  static const Color primary = AetherColorPrimitives.accent400;

  /// Hover / brighter accent.
  static const Color hover = AetherColorPrimitives.accent500;

  /// Muted accent fill (selected sidebar item background).
  static const Color muted = AetherColorPrimitives.accent100;

  /// Soft accent container.
  static const Color container = AetherColorPrimitives.accent50;

  /// On-accent text/icon.
  static const Color onAccent = AetherColorPrimitives.neutral1000;
}

/// Accent for light theme (plan primary #6558D3).
abstract final class AetherLightAccent {
  static const Color primary = AetherColorPrimitives.accentLight;
  static const Color hover = AetherColorPrimitives.accentLightHover;
  static const Color muted = AetherColorPrimitives.accentLightMuted;
  static const Color container = AetherColorPrimitives.accentLightContainer;
  static const Color onAccent = AetherColorPrimitives.neutral1000;
}

/// Theme-aware token bundle. Prefer this over static AetherSurfaces when
/// the widget must respect the active ThemeData.brightness.
@immutable
class AetherThemeTokens extends ThemeExtension<AetherThemeTokens> {
  const AetherThemeTokens({
    required this.canvas,
    required this.chrome,
    required this.sidebar,
    required this.panel,
    required this.editor,
    required this.tab,
    required this.tabActive,
    required this.input,
    required this.elevated,
    required this.hover,
    required this.active,
    required this.popup,
    required this.dialog,
    required this.overlay,
    required this.tooltip,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textDisabled,
    required this.accent,
    required this.accentHover,
    required this.accentMuted,
    required this.onAccent,
  });

  final Color canvas;
  final Color chrome;
  final Color sidebar;
  final Color panel;
  final Color editor;
  final Color tab;
  final Color tabActive;
  final Color input;
  final Color elevated;
  final Color hover;
  final Color active;
  final Color popup;
  final Color dialog;
  final Color overlay;
  final Color tooltip;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textDisabled;
  final Color accent;
  final Color accentHover;
  final Color accentMuted;
  final Color onAccent;

  static AetherThemeTokens dark() => AetherThemeTokens(
        canvas: AetherSurfaces.canvas,
        chrome: AetherSurfaces.chrome,
        sidebar: AetherSurfaces.sidebar,
        panel: AetherSurfaces.panel,
        editor: AetherSurfaces.editor,
        tab: AetherSurfaces.tab,
        tabActive: AetherSurfaces.tabActive,
        input: AetherSurfaces.input,
        elevated: AetherSurfaces.elevated,
        hover: AetherSurfaces.hover,
        active: AetherSurfaces.active,
        popup: AetherSurfaces.popup,
        dialog: AetherSurfaces.dialog,
        overlay: AetherSurfaces.overlay,
        tooltip: AetherSurfaces.tooltip,
        border: AetherColorPrimitives.withAlpha(
            AetherColorPrimitives.neutral1000, 0.14),
        textPrimary: AetherTextColors.primary,
        textSecondary: AetherTextColors.secondary,
        textTertiary: AetherTextColors.tertiary,
        textDisabled: AetherTextColors.disabled,
        accent: AetherAccent.primary,
        accentHover: AetherAccent.hover,
        accentMuted: AetherAccent.muted,
        onAccent: AetherAccent.onAccent,
      );

  static AetherThemeTokens light() => AetherThemeTokens(
        canvas: AetherLightSurfaces.canvas,
        chrome: AetherLightSurfaces.chrome,
        sidebar: AetherLightSurfaces.sidebar,
        panel: AetherLightSurfaces.panel,
        editor: AetherLightSurfaces.editor,
        tab: AetherLightSurfaces.tab,
        tabActive: AetherLightSurfaces.tabActive,
        input: AetherLightSurfaces.input,
        elevated: AetherLightSurfaces.elevated,
        hover: AetherLightSurfaces.hover,
        active: AetherLightSurfaces.active,
        popup: AetherLightSurfaces.popup,
        dialog: AetherLightSurfaces.dialog,
        overlay: AetherLightSurfaces.overlay,
        tooltip: AetherLightSurfaces.tooltip,
        border: AetherLightSurfaces.border,
        textPrimary: AetherLightTextColors.primary,
        textSecondary: AetherLightTextColors.secondary,
        textTertiary: AetherLightTextColors.tertiary,
        textDisabled: AetherLightTextColors.disabled,
        accent: AetherLightAccent.primary,
        accentHover: AetherLightAccent.hover,
        accentMuted: AetherLightAccent.muted,
        onAccent: AetherLightAccent.onAccent,
      );

  static AetherThemeTokens of(BuildContext context) {
    return Theme.of(context).extension<AetherThemeTokens>() ??
        (Theme.of(context).brightness == Brightness.light
            ? AetherThemeTokens.light()
            : AetherThemeTokens.dark());
  }

  @override
  AetherThemeTokens copyWith({
    Color? canvas,
    Color? chrome,
    Color? sidebar,
    Color? panel,
    Color? editor,
    Color? tab,
    Color? tabActive,
    Color? input,
    Color? elevated,
    Color? hover,
    Color? active,
    Color? popup,
    Color? dialog,
    Color? overlay,
    Color? tooltip,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? textDisabled,
    Color? accent,
    Color? accentHover,
    Color? accentMuted,
    Color? onAccent,
  }) {
    return AetherThemeTokens(
      canvas: canvas ?? this.canvas,
      chrome: chrome ?? this.chrome,
      sidebar: sidebar ?? this.sidebar,
      panel: panel ?? this.panel,
      editor: editor ?? this.editor,
      tab: tab ?? this.tab,
      tabActive: tabActive ?? this.tabActive,
      input: input ?? this.input,
      elevated: elevated ?? this.elevated,
      hover: hover ?? this.hover,
      active: active ?? this.active,
      popup: popup ?? this.popup,
      dialog: dialog ?? this.dialog,
      overlay: overlay ?? this.overlay,
      tooltip: tooltip ?? this.tooltip,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      textDisabled: textDisabled ?? this.textDisabled,
      accent: accent ?? this.accent,
      accentHover: accentHover ?? this.accentHover,
      accentMuted: accentMuted ?? this.accentMuted,
      onAccent: onAccent ?? this.onAccent,
    );
  }

  @override
  AetherThemeTokens lerp(ThemeExtension<AetherThemeTokens>? other, double t) {
    if (other is! AetherThemeTokens) return this;
    return AetherThemeTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      chrome: Color.lerp(chrome, other.chrome, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      editor: Color.lerp(editor, other.editor, t)!,
      tab: Color.lerp(tab, other.tab, t)!,
      tabActive: Color.lerp(tabActive, other.tabActive, t)!,
      input: Color.lerp(input, other.input, t)!,
      elevated: Color.lerp(elevated, other.elevated, t)!,
      hover: Color.lerp(hover, other.hover, t)!,
      active: Color.lerp(active, other.active, t)!,
      popup: Color.lerp(popup, other.popup, t)!,
      dialog: Color.lerp(dialog, other.dialog, t)!,
      overlay: Color.lerp(overlay, other.overlay, t)!,
      tooltip: Color.lerp(tooltip, other.tooltip, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      textDisabled: Color.lerp(textDisabled, other.textDisabled, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentHover: Color.lerp(accentHover, other.accentHover, t)!,
      accentMuted: Color.lerp(accentMuted, other.accentMuted, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
    );
  }
}
