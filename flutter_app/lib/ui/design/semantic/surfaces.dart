import 'package:flutter/material.dart';

import '../foundation/colors.dart';

/// MekanZeka Semantic — Surface Hierarchy (DARK — default / backward-compatible)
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
abstract final class MekanSurfaces {
  /// Deepest workbench background (behind everything).
  static const Color canvas = MekanColorPrimitives.neutral0;

  /// Activity bar, title bar, status bar chrome.
  static const Color chrome = MekanColorPrimitives.neutral50;

  /// Primary / secondary sidebar.
  static const Color sidebar = MekanColorPrimitives.neutral100;

  /// Bottom panel, auxiliary panels.
  static const Color panel = MekanColorPrimitives.neutral100;

  /// Editor group background.
  static const Color editor = MekanColorPrimitives.neutral150;

  /// Inactive tab / tab strip.
  static const Color tab = MekanColorPrimitives.neutral100;

  /// Active tab.
  static const Color tabActive = MekanColorPrimitives.neutral200;

  /// Text inputs, search, comboboxes.
  static const Color input = MekanColorPrimitives.neutral200;

  /// Cards / sections inside panels (slightly raised via contrast).
  static const Color elevated = MekanColorPrimitives.neutral250;

  /// Hover wash target (applied as overlay, not a full surface).
  static const Color hover = MekanColorPrimitives.neutral300;

  /// Selected / active row surface.
  static const Color active = MekanColorPrimitives.neutral350;

  /// Floating UI: menus, popovers, command palette body.
  static const Color popup = MekanColorPrimitives.neutral300;

  /// Modal dialog body.
  static const Color dialog = MekanColorPrimitives.neutral250;

  /// Full-screen / modal scrim.
  static final Color overlay =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral0, 0.72);

  /// Tooltip background.
  static const Color tooltip = MekanColorPrimitives.neutral400;
}

/// Light-theme surface hierarchy (plan values).
/// Soft grey canvas + white panels. Use via [MekanThemeTokens] or
/// [buildMekanTheme(brightness: Brightness.light)].
abstract final class MekanLightSurfaces {
  static const Color canvas = MekanColorPrimitives.lightCanvas;
  static const Color chrome = MekanColorPrimitives.lightChrome;
  static const Color sidebar = MekanColorPrimitives.lightSidebar;
  static const Color panel = MekanColorPrimitives.lightPanel;
  static const Color editor = MekanColorPrimitives.lightPanel;
  static const Color tab = MekanColorPrimitives.lightChrome;
  static const Color tabActive = MekanColorPrimitives.lightPanel;
  static const Color input = MekanColorPrimitives.lightInput;
  static const Color elevated = MekanColorPrimitives.lightElevated;
  static const Color hover = MekanColorPrimitives.lightHover;
  static const Color active = MekanColorPrimitives.lightActive;
  static const Color popup = MekanColorPrimitives.lightPanel;
  static const Color dialog = MekanColorPrimitives.lightPanel;
  static final Color overlay =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.lightTextPrimary, 0.40);
  static const Color tooltip = MekanColorPrimitives.lightTextPrimary;
  static const Color border = MekanColorPrimitives.lightBorder;
  static const Color borderStrong = MekanColorPrimitives.lightBorderStrong;
}

/// Text colors on workbench surfaces (DARK).
abstract final class MekanTextColors {
  /// Primary readable text.
  static const Color primary = MekanColorPrimitives.neutral1000;

  /// Secondary / supporting text.
  static final Color secondary =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.70);

  /// Tertiary / placeholder / dim metadata.
  static final Color tertiary =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.45);

  /// Disabled.
  static final Color disabled =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.28);

  /// Accent-colored text (links, active labels).
  static const Color accent = MekanColorPrimitives.accent400;

  /// Inverse (on light accent fills).
  static const Color inverse = MekanColorPrimitives.neutral0;
}

/// Text colors for light theme.
abstract final class MekanLightTextColors {
  static const Color primary = MekanColorPrimitives.lightTextPrimary;
  static const Color secondary = MekanColorPrimitives.lightTextSecondary;
  static const Color tertiary = MekanColorPrimitives.lightTextTertiary;
  static const Color disabled = MekanColorPrimitives.lightTextDisabled;
  static const Color accent = MekanColorPrimitives.accentLight;
  static const Color inverse = MekanColorPrimitives.neutral1000;
}

/// Accent usage — intentional emphasis only (DARK).
abstract final class MekanAccent {
  /// Primary accent (focus, active item, agent activity, key action).
  static const Color primary = MekanColorPrimitives.accent400;

  /// Hover / brighter accent.
  static const Color hover = MekanColorPrimitives.accent500;

  /// Muted accent fill (selected sidebar item background).
  static const Color muted = MekanColorPrimitives.accent100;

  /// Soft accent container.
  static const Color container = MekanColorPrimitives.accent50;

  /// On-accent text/icon.
  static const Color onAccent = MekanColorPrimitives.neutral1000;
}

/// Accent for light theme (plan primary #6558D3).
abstract final class MekanLightAccent {
  static const Color primary = MekanColorPrimitives.accentLight;
  static const Color hover = MekanColorPrimitives.accentLightHover;
  static const Color muted = MekanColorPrimitives.accentLightMuted;
  static const Color container = MekanColorPrimitives.accentLightContainer;
  static const Color onAccent = MekanColorPrimitives.neutral1000;
}

/// Theme-aware token bundle. Prefer this over static MekanSurfaces when
/// the widget must respect the active ThemeData.brightness.
@immutable
class MekanThemeTokens extends ThemeExtension<MekanThemeTokens> {
  const MekanThemeTokens({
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

  static MekanThemeTokens dark() => MekanThemeTokens(
        canvas: MekanSurfaces.canvas,
        chrome: MekanSurfaces.chrome,
        sidebar: MekanSurfaces.sidebar,
        panel: MekanSurfaces.panel,
        editor: MekanSurfaces.editor,
        tab: MekanSurfaces.tab,
        tabActive: MekanSurfaces.tabActive,
        input: MekanSurfaces.input,
        elevated: MekanSurfaces.elevated,
        hover: MekanSurfaces.hover,
        active: MekanSurfaces.active,
        popup: MekanSurfaces.popup,
        dialog: MekanSurfaces.dialog,
        overlay: MekanSurfaces.overlay,
        tooltip: MekanSurfaces.tooltip,
        border: MekanColorPrimitives.withAlpha(
            MekanColorPrimitives.neutral1000, 0.14),
        textPrimary: MekanTextColors.primary,
        textSecondary: MekanTextColors.secondary,
        textTertiary: MekanTextColors.tertiary,
        textDisabled: MekanTextColors.disabled,
        accent: MekanAccent.primary,
        accentHover: MekanAccent.hover,
        accentMuted: MekanAccent.muted,
        onAccent: MekanAccent.onAccent,
      );

  static MekanThemeTokens light() => MekanThemeTokens(
        canvas: MekanLightSurfaces.canvas,
        chrome: MekanLightSurfaces.chrome,
        sidebar: MekanLightSurfaces.sidebar,
        panel: MekanLightSurfaces.panel,
        editor: MekanLightSurfaces.editor,
        tab: MekanLightSurfaces.tab,
        tabActive: MekanLightSurfaces.tabActive,
        input: MekanLightSurfaces.input,
        elevated: MekanLightSurfaces.elevated,
        hover: MekanLightSurfaces.hover,
        active: MekanLightSurfaces.active,
        popup: MekanLightSurfaces.popup,
        dialog: MekanLightSurfaces.dialog,
        overlay: MekanLightSurfaces.overlay,
        tooltip: MekanLightSurfaces.tooltip,
        border: MekanLightSurfaces.border,
        textPrimary: MekanLightTextColors.primary,
        textSecondary: MekanLightTextColors.secondary,
        textTertiary: MekanLightTextColors.tertiary,
        textDisabled: MekanLightTextColors.disabled,
        accent: MekanLightAccent.primary,
        accentHover: MekanLightAccent.hover,
        accentMuted: MekanLightAccent.muted,
        onAccent: MekanLightAccent.onAccent,
      );

  static MekanThemeTokens of(BuildContext context) {
    return Theme.of(context).extension<MekanThemeTokens>() ??
        (Theme.of(context).brightness == Brightness.light
            ? MekanThemeTokens.light()
            : MekanThemeTokens.dark());
  }

  @override
  MekanThemeTokens copyWith({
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
    return MekanThemeTokens(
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
  MekanThemeTokens lerp(ThemeExtension<MekanThemeTokens>? other, double t) {
    if (other is! MekanThemeTokens) return this;
    return MekanThemeTokens(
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
