import 'package:flutter/material.dart';

import '../foundation/colors.dart';
import 'surfaces.dart';

/// MekanZeka Semantic — Editor Tokens
///
/// Colors and roles specific to the code editor surface:
/// line numbers, current line, selection, matches, breakpoints, diff gutters.
abstract final class MekanEditor {
  // ─── Surfaces ────────────────────────────────────────────────────────────

  static const Color background = MekanSurfaces.editor;
  static const Color gutter = MekanColorPrimitives.neutral100;
  static const Color lineNumber = MekanColorPrimitives.neutral600;
  static const Color lineNumberActive = MekanColorPrimitives.neutral800;

  // ─── Cursor & selection ──────────────────────────────────────────────────

  static const Color cursor = MekanColorPrimitives.accent400;
  static final Color selection =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.accent400, 0.28);
  static final Color selectionInactive =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral700, 0.30);

  // ─── Current line / find ─────────────────────────────────────────────────

  static final Color currentLine =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.04);
  static final Color findMatch =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.amber400, 0.30);
  static final Color findMatchActive =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.amber400, 0.50);

  // ─── Breakpoints / debugging ─────────────────────────────────────────────

  static const Color breakpoint = MekanColorPrimitives.red400;
  static final Color breakpointBg =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.red400, 0.12);
  static const Color debugCurrentLine = MekanColorPrimitives.amber400;

  // ─── Indent guides ───────────────────────────────────────────────────────

  static final Color indentGuide =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.06);
  static final Color indentGuideActive =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.14);

  // ─── Bracket match ───────────────────────────────────────────────────────

  static final Color bracketMatch =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.accent400, 0.25);

  // ─── Error / warning squiggles ────────────────────────────────────────────

  static const Color errorSquiggle = MekanColorPrimitives.red400;
  static const Color warningSquiggle = MekanColorPrimitives.amber400;
  static const Color infoSquiggle = MekanColorPrimitives.blue400;

  // ─── Minimap ─────────────────────────────────────────────────────────────

  static final Color minimapBackground =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral0, 0.50);
  static final Color minimapSlider =
      MekanColorPrimitives.withAlpha(MekanColorPrimitives.neutral1000, 0.12);
}
