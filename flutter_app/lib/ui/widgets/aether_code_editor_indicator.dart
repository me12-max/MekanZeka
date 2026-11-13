part of 'aether_code_editor.dart';

// ── Indicator: line numbers + folding + diff gutter + multi-cursor marks ──

class _AetherIndicator extends StatelessWidget {
  const _AetherIndicator({
    required this.editingController,
    required this.chunkController,
    required this.notifier,
    this.diffLines,
    this.problemLines,
    this.onProblemLineTap,
    this.extraCursors = const [],
    this.showNumbers = true,
  });

  final CodeLineEditingController editingController;
  final CodeChunkController chunkController;
  final CodeIndicatorValueNotifier notifier;
  final Map<int, DiffLineKind>? diffLines;
  final Map<int, ProblemLineKind>? problemLines;

  /// Sorunlu satırın gutter noktasına dokunulunca (0 tabanlı satır).
  final ValueChanged<int>? onProblemLineTap;
  final List<_CursorPos> extraCursors;

  /// Kapalıyken yalnızca (varsa) diff şeridi için dar bir boşluk bırakılır.
  final bool showNumbers;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final marks = diffLines;
    final problems = problemLines;
    final hasMarks = marks != null && marks.isNotEmpty;
    final hasProblems = problems != null && problems.isNotEmpty;

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Multi-cursor marks
        if (extraCursors.isNotEmpty)
          _MultiCursorGutter(
            cursors: extraCursors,
          ),
        if (showNumbers) ...[
          DefaultCodeLineNumber(
            controller: editingController,
            notifier: notifier,
          ),
          DefaultCodeChunkIndicator(
            width: 16,
            controller: chunkController,
            notifier: notifier,
          ),
        ] else
          const SizedBox(width: 8),
      ],
    );
    if (!hasMarks && !hasProblems) return row;

    // Diff şeridi YERLEŞİME KATILMAZ (metni kaydırmaz): satır numaralarının
    // üstüne, editörün kendi satır geometrisiyle (paragraph.top/height) çizilir.
    // Sarma/katlama açıkken de doğrudur.
    //
    // CodeIndicatorValueNotifier = ValueNotifier<CodeIndicatorValue?>
    // → ValueListenableBuilder generic tipi nullable olmalı.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        row,
        if (hasMarks)
          Positioned(
            left: 0,
            top: 0,
            width: 3,
            child: IgnorePointer(
              child: ValueListenableBuilder<CodeIndicatorValue?>(
                valueListenable: notifier,
                builder: (context, value, _) {
                  if (value == null) return const SizedBox.shrink();
                  return CustomPaint(
                    size: const Size(3, 1),
                    painter: _DiffStripPainter(
                      marks: marks,
                      paragraphs: value.paragraphs,
                      colorOf: (k) => _diffColor(k, isDark),
                    ),
                  );
                },
              ),
            ),
          ),
        if (hasProblems)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 14,
            child: ValueListenableBuilder<CodeIndicatorValue?>(
              valueListenable: notifier,
              builder: (context, value, _) {
                if (value == null) return const SizedBox.shrink();
                final onTap = onProblemLineTap;
                return GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTapUp: onTap == null
                      ? null
                      : (d) {
                          final line = problemLineAtOffset(
                            problems.keys.toSet(),
                            [
                              for (final p in value.paragraphs)
                                (index: p.index, top: p.top, height: p.height),
                            ],
                            d.localPosition.dy,
                          );
                          if (line != null) onTap(line);
                        },
                  child: CustomPaint(
                    painter: _ProblemDotsPainter(
                      problems: problems,
                      paragraphs: value.paragraphs,
                      errorColor:
                          isDark ? AetherStatus.danger : AetherLightStatus.danger,
                      warningColor: isDark
                          ? AetherStatus.warning
                          : AetherLightStatus.warning,
                    ),
                    child: const SizedBox.expand(),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

Color _diffColor(DiffLineKind kind, bool isDark) {
  switch (kind) {
    case DiffLineKind.added:
      return isDark ? AetherGit.added : AetherGit.addedLight;
    case DiffLineKind.deleted:
      return isDark ? AetherGit.deleted : AetherGit.deletedLight;
    case DiffLineKind.modified:
      return isDark ? AetherGit.modified : AetherGit.modifiedLight;
    case DiffLineKind.none:
      return Colors.transparent;
  }
}

/// Görünen her paragraf için (satır dizini → işaret) şerit çizer.
/// `deleted`: satırın ÜST kenarında ince çizgi (silinen yer burada).
class _DiffStripPainter extends CustomPainter {
  _DiffStripPainter({
    required this.marks,
    required this.paragraphs,
    required this.colorOf,
  });

  final Map<int, DiffLineKind> marks;
  final List<CodeLineRenderParagraph> paragraphs;
  final Color Function(DiffLineKind) colorOf;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (final p in paragraphs) {
      final kind = marks[p.index];
      if (kind == null || kind == DiffLineKind.none) continue;
      paint.color = colorOf(kind);
      if (kind == DiffLineKind.deleted) {
        canvas.drawRect(Rect.fromLTWH(0, p.top - 1, 3, 2), paint);
      } else {
        canvas.drawRect(Rect.fromLTWH(0, p.top, 3, p.height), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DiffStripPainter old) =>
      old.marks != marks || !identical(old.paragraphs, paragraphs);
}

class _MultiCursorGutter extends StatelessWidget {
  const _MultiCursorGutter({
    required this.cursors,
  });

  final List<_CursorPos> cursors;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 6,
      child: CustomPaint(
        painter: _CursorMarksPainter(
          cursors: cursors,
          color: AetherEditor.cursor,
          // Best-effort: use a fixed line height estimate for marks.
          lineHeight: (AetherTypography.code.fontSize ?? 13.5) * 1.55,
        ),
      ),
    );
  }
}

class _CursorMarksPainter extends CustomPainter {
  _CursorMarksPainter({
    required this.cursors,
    required this.color,
    required this.lineHeight,
  });

  final List<_CursorPos> cursors;
  final Color color;
  final double lineHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (final c in cursors) {
      final y = c.line * lineHeight + lineHeight * 0.25;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(1, y, 4, lineHeight * 0.5),
          const Radius.circular(1),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CursorMarksPainter old) =>
      old.cursors != cursors;
}

class _MultiCursorBadge extends StatelessWidget {
  const _MultiCursorBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final tokens = AetherThemeTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.elevated,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: tokens.chrome),
      ),
      child: Text(
        context.l10n.cursorsCount(count),
        style: TextStyle(fontSize: 11, color: tokens.textSecondary),
      ),
    );
  }
}

/// Sorunlu satırların başına küçük nokta çizer (editörün satır geometrisiyle).
class _ProblemDotsPainter extends CustomPainter {
  _ProblemDotsPainter({
    required this.problems,
    required this.paragraphs,
    required this.errorColor,
    required this.warningColor,
  });

  final Map<int, ProblemLineKind> problems;
  final List<CodeLineRenderParagraph> paragraphs;
  final Color errorColor;
  final Color warningColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (final p in paragraphs) {
      final kind = problems[p.index];
      if (kind == null) continue;
      paint.color = kind == ProblemLineKind.error ? errorColor : warningColor;
      // Sarılmış satırda yalnızca ilk görsel satırın ortasına.
      final lineH = p.height > 22 ? 20.0 : p.height;
      canvas.drawCircle(Offset(3, p.top + lineH / 2), 2.5, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ProblemDotsPainter old) =>
      old.problems != problems || !identical(old.paragraphs, paragraphs);
}
