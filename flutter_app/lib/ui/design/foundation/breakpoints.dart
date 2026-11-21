import 'package:flutter/material.dart';

/// MekanZeka Foundation — Window Size Classes
///
/// Width-based, device-agnostic. Prefer these over isMobile/isDesktop thinking.
enum MekanWindowClass {
  /// < 600 — single-column, bottom nav or drawer.
  compact,

  /// 600–899 — narrow workbench, collapsible sidebar.
  medium,

  /// 900–1199 — standard workbench with permanent sidebar.
  expanded,

  /// 1200–1599 — wide workbench, optional secondary sidebar.
  wide,

  /// ≥ 1600 — ultra-wide, multi-pane layouts comfortable.
  ultraWide,
}

/// High-level layout mode derived from window class.
enum MekanLayoutMode {
  /// Compact phone-like shell.
  mobile,

  /// Tablet / narrow desktop with toggleable chrome.
  tablet,

  /// Full IDE workbench (sidebar + editor + panel).
  workbench,

  /// Wide workbench with secondary sidebar / multi-editor groups.
  wideWorkbench,
}

/// Breakpoint thresholds and helpers.
abstract final class MekanBreakpoints {
  static const double compactMax = 600;
  static const double mediumMax = 900;
  static const double expandedMax = 1200;
  static const double wideMax = 1600;

  static double widthOf(BuildContext context) =>
      MediaQuery.sizeOf(context).width;

  static MekanWindowClass windowClassOf(BuildContext context) {
    final w = widthOf(context);
    if (w < compactMax) return MekanWindowClass.compact;
    if (w < mediumMax) return MekanWindowClass.medium;
    if (w < expandedMax) return MekanWindowClass.expanded;
    if (w < wideMax) return MekanWindowClass.wide;
    return MekanWindowClass.ultraWide;
  }

  static MekanLayoutMode layoutModeOf(BuildContext context) {
    switch (windowClassOf(context)) {
      case MekanWindowClass.compact:
        return MekanLayoutMode.mobile;
      case MekanWindowClass.medium:
        return MekanLayoutMode.tablet;
      case MekanWindowClass.expanded:
        return MekanLayoutMode.workbench;
      case MekanWindowClass.wide:
      case MekanWindowClass.ultraWide:
        return MekanLayoutMode.wideWorkbench;
    }
  }

  // ─── Layout constants ────────────────────────────────────────────────────

  static const double activityBarWidth = 48;
  static const double sidebarDefaultWidth = 260;
  static const double sidebarMinWidth = 160;
  static const double sidebarMaxWidth = 480;
  static const double secondarySidebarDefaultWidth = 280;
  static const double bottomPanelDefaultHeight = 220;
  static const double bottomPanelMinHeight = 100;
  static const double contentMaxWidth = 900;
  static const double formMaxWidth = 480;

  // ─── Queries ─────────────────────────────────────────────────────────────

  static bool showPermanentSidebar(BuildContext context) =>
      widthOf(context) >= mediumMax;

  static bool showSecondarySidebar(BuildContext context) =>
      widthOf(context) >= expandedMax;

  static bool useMasterDetail(BuildContext context) =>
      widthOf(context) >= mediumMax;

  static int editorGroupColumns(BuildContext context) {
    final w = widthOf(context);
    if (w < mediumMax) return 1;
    if (w < wideMax) return 2;
    return 3;
  }
}

extension MekanBreakpointX on BuildContext {
  MekanWindowClass get windowClass => MekanBreakpoints.windowClassOf(this);
  MekanLayoutMode get layoutMode => MekanBreakpoints.layoutModeOf(this);
}
