import 'package:flutter/material.dart';

import '../foundation/colors.dart';

/// Git change kind used across explorer, diff, SCM views.
enum MekanGitChange {
  added,
  modified,
  deleted,
  renamed,
  untracked,
  conflict,
  ignored,
  staged,
}

/// MekanZeka Semantic — Git State Colors
///
/// First-class git visual language. Same colors in explorer badges,
/// diff gutters, SCM lists, and status bar.
///
/// Dark values remain the static defaults (backward compatible).
/// Prefer [MekanGit.colorOfFor] when the widget must respect brightness.
abstract final class MekanGit {
  // Dark / default (high chroma on dark surfaces)
  static const Color added = MekanColorPrimitives.green400;
  static const Color modified = MekanColorPrimitives.amber400;
  static const Color deleted = MekanColorPrimitives.red400;
  static const Color renamed = MekanColorPrimitives.blue400;
  static const Color untracked = MekanColorPrimitives.teal400;
  static const Color conflict = MekanColorPrimitives.purple400;
  static const Color ignored = MekanColorPrimitives.neutral600;
  static const Color staged = MekanColorPrimitives.accent400;

  // Light-theme foregrounds (plan-aligned solid statuses for contrast on white)
  static const Color addedLight = MekanColorPrimitives.lightSuccess;
  static const Color modifiedLight = MekanColorPrimitives.lightWarning;
  static const Color deletedLight = MekanColorPrimitives.lightDanger;
  static const Color renamedLight = MekanColorPrimitives.lightInfo;
  static const Color untrackedLight = Color(0xFF0F766E);
  static const Color conflictLight = Color(0xFF7C3AED);
  static const Color ignoredLight = MekanColorPrimitives.lightTextTertiary;
  static const Color stagedLight = MekanColorPrimitives.accentLight;

  /// Diff line backgrounds (editor gutter / inline diff).
  static final Color diffAddedBg =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.green400, 0.12);
  static final Color diffDeletedBg =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.red400, 0.12);
  static final Color diffModifiedBg =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.amber400, 0.10);

  static final Color diffAddedBgLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.lightSuccess, 0.12);
  static final Color diffDeletedBgLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.lightDanger, 0.12);
  static final Color diffModifiedBgLight =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.lightWarning, 0.12);

  static Color colorOf(MekanGitChange change) {
    switch (change) {
      case MekanGitChange.added:
        return added;
      case MekanGitChange.modified:
        return modified;
      case MekanGitChange.deleted:
        return deleted;
      case MekanGitChange.renamed:
        return renamed;
      case MekanGitChange.untracked:
        return untracked;
      case MekanGitChange.conflict:
        return conflict;
      case MekanGitChange.ignored:
        return ignored;
      case MekanGitChange.staged:
        return staged;
    }
  }

  /// Brightness-aware git color for explorer / SCM / diff text.
  static Color colorOfFor(BuildContext context, MekanGitChange change) {
    final light = Theme.of(context).brightness == Brightness.light;
    if (!light) return colorOf(change);
    switch (change) {
      case MekanGitChange.added:
        return addedLight;
      case MekanGitChange.modified:
        return modifiedLight;
      case MekanGitChange.deleted:
        return deletedLight;
      case MekanGitChange.renamed:
        return renamedLight;
      case MekanGitChange.untracked:
        return untrackedLight;
      case MekanGitChange.conflict:
        return conflictLight;
      case MekanGitChange.ignored:
        return ignoredLight;
      case MekanGitChange.staged:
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
  static String badgeOf(MekanGitChange change) {
    switch (change) {
      case MekanGitChange.added:
        return 'A';
      case MekanGitChange.modified:
        return 'M';
      case MekanGitChange.deleted:
        return 'D';
      case MekanGitChange.renamed:
        return 'R';
      case MekanGitChange.untracked:
        return 'U';
      case MekanGitChange.conflict:
        return 'C';
      case MekanGitChange.ignored:
        return 'I';
      case MekanGitChange.staged:
        return 'S';
    }
  }
}
