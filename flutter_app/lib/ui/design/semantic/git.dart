import 'package:flutter/material.dart';

import '../foundation/colors.dart';

/// Git change kind used across explorer, diff, SCM views.
enum AetherGitChange {
  added,
  modified,
  deleted,
  renamed,
  untracked,
  conflict,
  ignored,
  staged,
}

/// AetherOS Semantic — Git State Colors
///
/// First-class git visual language. Same colors in explorer badges,
/// diff gutters, SCM lists, and status bar.
///
/// Dark values remain the static defaults (backward compatible).
/// Prefer [AetherGit.colorOfFor] when the widget must respect brightness.
abstract final class AetherGit {
  // Dark / default (high chroma on dark surfaces)
  static const Color added = AetherColorPrimitives.green400;
  static const Color modified = AetherColorPrimitives.amber400;
  static const Color deleted = AetherColorPrimitives.red400;
  static const Color renamed = AetherColorPrimitives.blue400;
  static const Color untracked = AetherColorPrimitives.teal400;
  static const Color conflict = AetherColorPrimitives.purple400;
  static const Color ignored = AetherColorPrimitives.neutral600;
  static const Color staged = AetherColorPrimitives.accent400;

  // Light-theme foregrounds (plan-aligned solid statuses for contrast on white)
  static const Color addedLight = AetherColorPrimitives.lightSuccess;
  static const Color modifiedLight = AetherColorPrimitives.lightWarning;
  static const Color deletedLight = AetherColorPrimitives.lightDanger;
  static const Color renamedLight = AetherColorPrimitives.lightInfo;
  static const Color untrackedLight = Color(0xFF0F766E);
  static const Color conflictLight = Color(0xFF7C3AED);
  static const Color ignoredLight = AetherColorPrimitives.lightTextTertiary;
  static const Color stagedLight = AetherColorPrimitives.accentLight;

  /// Diff line backgrounds (editor gutter / inline diff).
  static final Color diffAddedBg =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.green400, 0.12);
  static final Color diffDeletedBg =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.red400, 0.12);
  static final Color diffModifiedBg =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.amber400, 0.10);

  static final Color diffAddedBgLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.lightSuccess, 0.12);
  static final Color diffDeletedBgLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.lightDanger, 0.12);
  static final Color diffModifiedBgLight =
      AetherColorPrimitives.withAlpha(AetherColorPrimitives.lightWarning, 0.12);

  static Color colorOf(AetherGitChange change) {
    switch (change) {
      case AetherGitChange.added:
        return added;
      case AetherGitChange.modified:
        return modified;
      case AetherGitChange.deleted:
        return deleted;
      case AetherGitChange.renamed:
        return renamed;
      case AetherGitChange.untracked:
        return untracked;
      case AetherGitChange.conflict:
        return conflict;
      case AetherGitChange.ignored:
        return ignored;
      case AetherGitChange.staged:
        return staged;
    }
  }

  /// Brightness-aware git color for explorer / SCM / diff text.
  static Color colorOfFor(BuildContext context, AetherGitChange change) {
    final light = Theme.of(context).brightness == Brightness.light;
    if (!light) return colorOf(change);
    switch (change) {
      case AetherGitChange.added:
        return addedLight;
      case AetherGitChange.modified:
        return modifiedLight;
      case AetherGitChange.deleted:
        return deletedLight;
      case AetherGitChange.renamed:
        return renamedLight;
      case AetherGitChange.untracked:
        return untrackedLight;
      case AetherGitChange.conflict:
        return conflictLight;
      case AetherGitChange.ignored:
        return ignoredLight;
      case AetherGitChange.staged:
        return stagedLight;
    }
  }

  static Color diffLineColor(BuildContext context, String line) {
    final light = Theme.of(context).brightness == Brightness.light;
    if (line.startsWith('+')) {
      return light ? addedLight : added;
    }
    if (line.startsWith('-')) {
      return light ? deletedLight : deleted;
    }
    return Theme.of(context).colorScheme.onSurface;
  }

  static Color diffLineBackground(BuildContext context, String line) {
    final light = Theme.of(context).brightness == Brightness.light;
    if (line.startsWith('+')) {
      return light ? diffAddedBgLight : diffAddedBg;
    }
    if (line.startsWith('-')) {
      return light ? diffDeletedBgLight : diffDeletedBg;
    }
    return Colors.transparent;
  }

  /// Single-letter badge label (M, A, D, R, U, C, I, S).
  static String badgeOf(AetherGitChange change) {
    switch (change) {
      case AetherGitChange.added:
        return 'A';
      case AetherGitChange.modified:
        return 'M';
      case AetherGitChange.deleted:
        return 'D';
      case AetherGitChange.renamed:
        return 'R';
      case AetherGitChange.untracked:
        return 'U';
      case AetherGitChange.conflict:
        return 'C';
      case AetherGitChange.ignored:
        return 'I';
      case AetherGitChange.staged:
        return 'S';
    }
  }
}
