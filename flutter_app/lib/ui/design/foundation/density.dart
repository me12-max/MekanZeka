import 'package:flutter/material.dart';

/// MekanZeka Foundation — Density
///
/// Four workbench density modes. Density primarily affects row heights,
/// tree indentation visual weight, and toolbar padding — not overall scale.
enum MekanDensityMode {
  /// Touch-first / mobile.
  comfortable,

  /// Default desktop workbench.
  standard,

  /// Code, terminal, git, explorer — denser rows.
  compact,

  /// Large repositories, data-heavy tables, log streams.
  ultraCompact,
}

/// Density token values resolved per [MekanDensityMode].
abstract final class MekanDensity {
  // ─── Material bridges ────────────────────────────────────────────────────

  static const VisualDensity materialStandard = VisualDensity.standard;
  static const VisualDensity materialCompact = VisualDensity.compact;
  static const VisualDensity materialComfortable = VisualDensity.comfortable;

  // ─── Touch targets ───────────────────────────────────────────────────────

  static const double minTouchTarget = 48.0;
  static const double minTouchTargetCompact = 36.0;

  // ─── Resolve helpers ─────────────────────────────────────────────────────

  static double rowHeight(MekanDensityMode mode) {
    switch (mode) {
      case MekanDensityMode.comfortable:
        return 40;
      case MekanDensityMode.standard:
        return 32;
      case MekanDensityMode.compact:
        return 26;
      case MekanDensityMode.ultraCompact:
        return 22;
    }
  }

  static double treeRowHeight(MekanDensityMode mode) => rowHeight(mode);

  static double toolbarHeight(MekanDensityMode mode) {
    switch (mode) {
      case MekanDensityMode.comfortable:
        return 44;
      case MekanDensityMode.standard:
        return 36;
      case MekanDensityMode.compact:
        return 32;
      case MekanDensityMode.ultraCompact:
        return 28;
    }
  }

  static double tabHeight(MekanDensityMode mode) {
    switch (mode) {
      case MekanDensityMode.comfortable:
        return 40;
      case MekanDensityMode.standard:
        return 34;
      case MekanDensityMode.compact:
        return 30;
      case MekanDensityMode.ultraCompact:
        return 26;
    }
  }

  static double inputHeight(MekanDensityMode mode) {
    switch (mode) {
      case MekanDensityMode.comfortable:
        return 40;
      case MekanDensityMode.standard:
        return 34;
      case MekanDensityMode.compact:
        return 30;
      case MekanDensityMode.ultraCompact:
        return 26;
    }
  }

  static double iconSize(MekanDensityMode mode) {
    switch (mode) {
      case MekanDensityMode.comfortable:
        return 20;
      case MekanDensityMode.standard:
        return 16;
      case MekanDensityMode.compact:
        return 14;
      case MekanDensityMode.ultraCompact:
        return 12;
    }
  }

  static double treeIndent(MekanDensityMode mode) {
    switch (mode) {
      case MekanDensityMode.comfortable:
        return 20;
      case MekanDensityMode.standard:
        return 16;
      case MekanDensityMode.compact:
        return 14;
      case MekanDensityMode.ultraCompact:
        return 12;
    }
  }

  static VisualDensity toVisualDensity(MekanDensityMode mode) {
    switch (mode) {
      case MekanDensityMode.comfortable:
        return materialComfortable;
      case MekanDensityMode.standard:
        return materialStandard;
      case MekanDensityMode.compact:
      case MekanDensityMode.ultraCompact:
        return materialCompact;
    }
  }
}
