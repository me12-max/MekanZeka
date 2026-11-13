import 'package:flutter/material.dart';

import '../foundation/borders.dart';
import '../foundation/colors.dart';
import 'status.dart';
import 'surfaces.dart';

/// Interaction state roles used across all workbench components.
enum AetherInteractionState {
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
class AetherInteractionStyle {
  const AetherInteractionStyle({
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

  AetherInteractionStyle copyWith({
    Color? background,
    Color? foreground,
    Color? icon,
    BorderSide? border,
    BorderSide? focusRing,
    MouseCursor? cursor,
    double? opacity,
  }) {
    return AetherInteractionStyle(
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

/// AetherOS Semantic — Interaction Tokens
///
/// Prefer [resolveFor] so light/dark washes and text colors match the theme.
abstract final class AetherInteraction {
  // Dark-oriented washes (legacy [resolve])
  static final Color _hoverWash =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral1000, 0.06);
  static final Color _pressedWash =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral1000, 0.10);
  static final Color _selectedWash =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.accent400, 0.12);
  static final Color _focusedWash =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.accent400, 0.08);
  static final Color _dropWash =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.accent400, 0.16);
  static final Color _draggedWash =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral1000, 0.08);
  static final Color _errorWash =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.red400, 0.10);
  static final Color _successWash =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.green400, 0.10);
  static final Color _disabledWash =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral0, 0.35);

  // Light-oriented washes (ink on white)
  static final Color _hoverWashLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral900, 0.05);
  static final Color _pressedWashLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral900, 0.08);
  static final Color _selectedWashLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.accentLight, 0.12);
  static final Color _focusedWashLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.accentLight, 0.08);
  static final Color _dropWashLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.accentLight, 0.14);
  static final Color _draggedWashLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.neutral900, 0.06);
  static final Color _errorWashLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.lightDanger, 0.10);
  static final Color _successWashLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.lightSuccess, 0.10);
  static final Color _disabledWashLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.lightCanvas, 0.55);

  /// Legacy dark-token resolve (backward compatible).
  static AetherInteractionStyle resolve(
    AetherInteractionState state, {
    Color base = AetherSurfaces.sidebar,
  }) {
    return _resolve(
      state,
      base: base,
      light: false,
    );
  }

  /// Brightness-aware resolve for workbench rows, tabs, lists.
  static AetherInteractionStyle resolveFor(
    BuildContext context,
    AetherInteractionState state, {
    Color? base,
  }) {
    final light = Theme.of(context).brightness == Brightness.light;
    final resolvedBase = base ??
        (light ? AetherLightSurfaces.sidebar : AetherSurfaces.sidebar);
    return _resolve(state, base: resolvedBase, light: light);
  }

  static AetherInteractionStyle _resolve(
    AetherInteractionState state, {
    required Color base,
    required bool light,
  }) {
    final fg = light
        ? AetherLightTextColors.primary
        : AetherTextColors.primary;
    final fgSecondary = light
        ? AetherLightTextColors.secondary
        : AetherTextColors.secondary;
    final fgDisabled = light
        ? AetherLightTextColors.disabled
        : AetherTextColors.disabled;
    final accent =
        light ? AetherColorPrimitives.accentLight : AetherAccent.primary;
    final danger =
        light ? AetherLightStatus.danger : AetherColorPrimitives.red400;
    final success =
        light ? AetherLightStatus.success : AetherColorPrimitives.green400;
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
        light ? AetherBorders.focusLight : AetherBorders.focus;

    switch (state) {
      case AetherInteractionState.rest:
        return AetherInteractionStyle(
          background: base,
          foreground: fg,
          icon: fgSecondary,
        );
      case AetherInteractionState.hover:
        return AetherInteractionStyle(
          background: Color.alphaBlend(hover, base),
          foreground: fg,
          icon: fg,
          cursor: SystemMouseCursors.click,
        );
      case AetherInteractionState.pressed:
        return AetherInteractionStyle(
          background: Color.alphaBlend(pressed, base),
          foreground: fg,
          icon: fg,
          cursor: SystemMouseCursors.click,
        );
      case AetherInteractionState.focused:
        return AetherInteractionStyle(
          background: Color.alphaBlend(focused, base),
          foreground: fg,
          icon: fg,
          focusRing: focusBorder,
        );
      case AetherInteractionState.selected:
        return AetherInteractionStyle(
          background: Color.alphaBlend(selected, base),
          foreground: fg,
          icon: accent,
          border: BorderSide(
            color: AetherColorPrimitives.withAlpha(accent, 0.35),
            width: 1,
          ),
        );
      case AetherInteractionState.disabled:
        return AetherInteractionStyle(
          background: Color.alphaBlend(disabled, base),
          foreground: fgDisabled,
          icon: fgDisabled,
          cursor: SystemMouseCursors.forbidden,
          opacity: 0.55,
        );
      case AetherInteractionState.loading:
        return AetherInteractionStyle(
          background: base,
          foreground: fgSecondary,
          icon: fgSecondary,
          cursor: SystemMouseCursors.progress,
          opacity: 0.85,
        );
      case AetherInteractionState.dragged:
        return AetherInteractionStyle(
          background: Color.alphaBlend(dragged, base),
          foreground: fg,
          icon: fg,
          cursor: SystemMouseCursors.grabbing,
          opacity: 0.75,
        );
      case AetherInteractionState.dropTarget:
        return AetherInteractionStyle(
          background: Color.alphaBlend(drop, base),
          foreground: fg,
          icon: accent,
          border: BorderSide(color: accent, width: 1.5),
          cursor: SystemMouseCursors.copy,
        );
      case AetherInteractionState.error:
        return AetherInteractionStyle(
          background: Color.alphaBlend(errorW, base),
          foreground: danger,
          icon: danger,
        );
      case AetherInteractionState.success:
        return AetherInteractionStyle(
          background: Color.alphaBlend(successW, base),
          foreground: success,
          icon: success,
        );
    }
  }

  static bool showFocusRing(AetherInteractionState state) =>
      state == AetherInteractionState.focused;
}
