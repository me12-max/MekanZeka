import 'package:flutter/material.dart';

import '../foundation/borders.dart';
import '../foundation/colors.dart';
import 'status.dart';
import 'surfaces.dart';

/// Interaction state roles used across all workbench components.
enum MekanInteractionState {
  rest,
  hover,
  pressed,
  focused,
  selected,
  disabled,
  loading,
  dragged,
  dropTarget,
  error,
  success,
}

/// Resolved visual style for a single interaction state.
@immutable
class MekanInteractionStyle {
  const MekanInteractionStyle({
    required this.background,
    required this.foreground,
    required this.icon,
    this.border,
    this.focusRing,
    this.cursor = SystemMouseCursors.basic,
    this.opacity = 1.0,
  });

  final Color background;
  final Color foreground;
  final Color icon;
  final BorderSide? border;
  final BorderSide? focusRing;
  final MouseCursor cursor;
  final double opacity;

  MekanInteractionStyle copyWith({
    Color? background,
    Color? foreground,
    Color? icon,
    BorderSide? border,
    BorderSide? focusRing,
    MouseCursor? cursor,
    double? opacity,
  }) {
    return MekanInteractionStyle(
      background: background ?? this.background,
      foreground: foreground ?? this.foreground,
      icon: icon ?? this.icon,
      border: border ?? this.border,
      focusRing: focusRing ?? this.focusRing,
      cursor: cursor ?? this.cursor,
      opacity: opacity ?? this.opacity,
    );
  }
}

/// MekanZeka Semantic — Interaction Tokens
///
/// Prefer [resolveFor] so light/dark washes and text colors match the theme.
abstract final class MekanInteraction {
  // Dark-oriented washes (legacy [resolve])
  static final Color _hoverWash =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.06);
  static final Color _pressedWash =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.10);
  static final Color _selectedWash =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.accent400, 0.12);
  static final Color _focusedWash =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.accent400, 0.08);
  static final Color _dropWash =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.accent400, 0.16);
  static final Color _draggedWash =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.08);
  static final Color _errorWash =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.red400, 0.10);
  static final Color _successWash =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.green400, 0.10);
  static final Color _disabledWash =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral0, 0.35);

  // Light-oriented washes (ink on white)
  static final Color _hoverWashLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral900, 0.05);
  static final Color _pressedWashLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral900, 0.08);
  static final Color _selectedWashLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.accentLight, 0.12);
  static final Color _focusedWashLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.accentLight, 0.08);
  static final Color _dropWashLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.accentLight, 0.14);
  static final Color _draggedWashLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral900, 0.06);
  static final Color _errorWashLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.lightDanger, 0.10);
  static final Color _successWashLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.lightSuccess, 0.10);
  static final Color _disabledWashLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.lightCanvas, 0.55);

  /// Legacy dark-token resolve (backward compatible).
  static MekanInteractionStyle resolve(
    MekanInteractionState state, {
    Color base = MekanSurfaces.sidebar,
  }) {
    return _resolve(
      state,
      base: base,
      light: false,
    );
  }

  /// Brightness-aware resolve for workbench rows, tabs, lists.
  static MekanInteractionStyle resolveFor(
    BuildContext context,
    MekanInteractionState state, {
    Color? base,
  }) {
    final light = Theme.of(context).brightness == Brightness.light;
    final resolvedBase = base ??
        (light ? MekanLightSurfaces.sidebar : MekanSurfaces.sidebar);
    return _resolve(state, base: resolvedBase, light: light);
  }

  static MekanInteractionStyle _resolve(
    MekanInteractionState state, {
    required Color base,
    required bool light,
  }) {
    final fg = light
        ? MekanLightTextColors.primary
        : MekanTextColors.primary;
    final fgSecondary = light
        ? MekanLightTextColors.secondary
        : MekanTextColors.secondary;
    final fgDisabled = light
        ? MekanLightTextColors.disabled
        : MekanTextColors.disabled;
    final accent =
        light ? MekanColorPrimitives.accentLight : MekanAccent.primary;
    final danger =
        light ? MekanLightStatus.danger : MekanColorPrimitives.red400;
    final success =
        light ? MekanLightStatus.success : MekanColorPrimitives.green400;
    final hover = light ? _hoverWashLight : _hoverWash;
    final pressed = light ? _pressedWashLight : _pressedWash;
    final selected = light ? _selectedWashLight : _selectedWash;
    final focused = light ? _focusedWashLight : _focusedWash;
    final drop = light ? _dropWashLight : _dropWash;
    final dragged = light ? _draggedWashLight : _draggedWash;
    final errorW = light ? _errorWashLight : _errorWash;
    final successW = light ? _successWashLight : _successWash;
    final disabled = light ? _disabledWashLight : _disabledWash;
    final focusBorder =
        light ? MekanBorders.focusLight : MekanBorders.focus;

    switch (state) {
      case MekanInteractionState.rest:
        return MekanInteractionStyle(
          background: base,
          foreground: fg,
          icon: fgSecondary,
        );
      case MekanInteractionState.hover:
        return MekanInteractionStyle(
          background: Color.alphaBlend(hover, base),
          foreground: fg,
          icon: fg,
          cursor: SystemMouseCursors.click,
        );
      case MekanInteractionState.pressed:
        return MekanInteractionStyle(
          background: Color.alphaBlend(pressed, base),
          foreground: fg,
          icon: fg,
          cursor: SystemMouseCursors.click,
        );
      case MekanInteractionState.focused:
        return MekanInteractionStyle(
          background: Color.alphaBlend(focused, base),
          foreground: fg,
          icon: fg,
          focusRing: focusBorder,
        );
      case MekanInteractionState.selected:
        return MekanInteractionStyle(
          background: Color.alphaBlend(selected, base),
          foreground: fg,
          icon: accent,
          border: BorderSide(
            color: MekanColorPrimitives.withAlpha(accent, 0.35),
            width: 1,
          ),
        );
      case MekanInteractionState.disabled:
        return MekanInteractionStyle(
          background: Color.alphaBlend(disabled, base),
          foreground: fgDisabled,
          icon: fgDisabled,
          cursor: SystemMouseCursors.forbidden,
          opacity: 0.55,
        );
      case MekanInteractionState.loading:
        return MekanInteractionStyle(
          background: base,
          foreground: fgSecondary,
          icon: fgSecondary,
          cursor: SystemMouseCursors.progress,
          opacity: 0.85,
        );
      case MekanInteractionState.dragged:
        return MekanInteractionStyle(
          background: Color.alphaBlend(dragged, base),
          foreground: fg,
          icon: fg,
          cursor: SystemMouseCursors.grabbing,
          opacity: 0.75,
        );
      case MekanInteractionState.dropTarget:
        return MekanInteractionStyle(
          background: Color.alphaBlend(drop, base),
          foreground: fg,
          icon: accent,
          border: BorderSide(color: accent, width: 1.5),
          cursor: SystemMouseCursors.copy,
        );
      case MekanInteractionState.error:
        return MekanInteractionStyle(
          background: Color.alphaBlend(errorW, base),
          foreground: danger,
          icon: danger,
        );
      case MekanInteractionState.success:
        return MekanInteractionStyle(
          background: Color.alphaBlend(successW, base),
          foreground: success,
          icon: success,
        );
    }
  }

  static bool showFocusRing(MekanInteractionState state) =>
      state == MekanInteractionState.focused;
}
