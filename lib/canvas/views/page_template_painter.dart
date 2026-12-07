import 'package:inkdesk/documents/models/document_models.dart';
import 'package:material_ui/material_ui.dart';

/// Vector painter rendering a [NotebookPage]'s background color and ruling/grid
/// template in page-local 72-DPI coordinates.
final class PageTemplatePainter extends CustomPainter {
  /// Creates a [PageTemplatePainter].
  const PageTemplatePainter({
    required this.page,
    this.isThumbnail = false,
  });

  /// Page descriptor controlling template, spacing, margins, and background.
  final NotebookPage page;

  /// When true, uses slightly thicker/coarser dots for crisp thumbnail legibility.
  final bool isThumbnail;

  /// Canonical ruling spacing in points for narrow/medium/wide ruled templates.
  static double spacingForTemplate(NotebookPage page) {
    return switch (page.template) {
      PageTemplateKind.ruledNarrow => 18,
      PageTemplateKind.ruledMedium => 24,
      PageTemplateKind.ruledWide => 32,
      PageTemplateKind.graph => page.rulingSpacing > 0 ? page.rulingSpacing : 20,
      PageTemplateKind.dotGrid =>
        page.rulingSpacing > 0 ? page.rulingSpacing : 20,
      PageTemplateKind.cornell => 24,
      PageTemplateKind.blank || PageTemplateKind.custom => page.rulingSpacing,
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bgColor = Color(page.backgroundColorValue);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = bgColor,
    );

    if (page.template == PageTemplateKind.blank ||
        page.template == PageTemplateKind.custom) {
      return;
    }

    final isDarkPaper = bgColor.computeLuminance() < 0.35;
    final lineColor = isDarkPaper
        ? const Color(0x2EFFFFFF)
        : const Color(0xFFCBD5E1);
    final majorLineColor = isDarkPaper
        ? const Color(0x4AFFFFFF)
        : const Color(0xFF94A3B8);
    final marginAccentColor = isDarkPaper
        ? const Color(0x55F87171)
        : const Color(0x77EF4444);

    final spacing = spacingForTemplate(page);
    final strokeWidth = isThumbnail ? 1.2 : 0.75;

    switch (page.template) {
      case PageTemplateKind.ruledNarrow:
      case PageTemplateKind.ruledMedium:
      case PageTemplateKind.ruledWide:
        _paintRuledLines(
          canvas,
          size,
          spacing: spacing,
          lineColor: lineColor,
          marginAccentColor: marginAccentColor,
          strokeWidth: strokeWidth,
        );
      case PageTemplateKind.graph:
        _paintGraphGrid(
          canvas,
          size,
          spacing: spacing,
          minorColor: lineColor,
          majorColor: majorLineColor,
          strokeWidth: strokeWidth,
        );
      case PageTemplateKind.dotGrid:
        _paintDotGrid(
          canvas,
          size,
          spacing: spacing,
          dotColor: majorLineColor,
        );
      case PageTemplateKind.cornell:
        _paintCornell(
          canvas,
          size,
          spacing: spacing,
          lineColor: lineColor,
          dividerColor: marginAccentColor,
          strokeWidth: strokeWidth,
        );
      case PageTemplateKind.blank:
      case PageTemplateKind.custom:
        break;
    }
  }

  void _paintRuledLines(
    Canvas canvas,
    Size size, {
    required double spacing,
    required Color lineColor,
    required Color marginAccentColor,
    required double strokeWidth,
  }) {
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = strokeWidth;

    final topStart = page.margin.top;
    final bottomLimit = size.height - page.margin.bottom;

    for (var y = topStart; y <= bottomLimit; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    // Subtle vertical margin rule.
    final marginPaint = Paint()
      ..color = marginAccentColor
      ..strokeWidth = strokeWidth * 1.1;
    final marginX = page.margin.left;
    if (marginX > 0 && marginX < size.width) {
      canvas.drawLine(Offset(marginX, 0), Offset(marginX, size.height), marginPaint);
    }
  }

  void _paintGraphGrid(
    Canvas canvas,
    Size size, {
    required double spacing,
    required Color minorColor,
    required Color majorColor,
    required double strokeWidth,
  }) {
    final minorPaint = Paint()
      ..color = minorColor
      ..strokeWidth = strokeWidth * 0.75;
    final majorPaint = Paint()
      ..color = majorColor
      ..strokeWidth = strokeWidth * 1.15;

    var col = 0;
    for (var x = 0.0; x <= size.width; x += spacing) {
      final paint = col % 5 == 0 ? majorPaint : minorPaint;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      col++;
    }

    var row = 0;
    for (var y = 0.0; y <= size.height; y += spacing) {
      final paint = row % 5 == 0 ? majorPaint : minorPaint;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      row++;
    }
  }

  void _paintDotGrid(
    Canvas canvas,
    Size size, {
    required double spacing,
    required Color dotColor,
  }) {
    final radius = isThumbnail ? 1.5 : 0.9;
    final paint = Paint()
      ..color = dotColor
      ..style = PaintingStyle.fill;

    final startX = page.margin.left / 2;
    final startY = page.margin.top / 2;
    for (var y = startY; y <= size.height - startY; y += spacing) {
      for (var x = startX; x <= size.width - startX; x += spacing) {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  void _paintCornell(
    Canvas canvas,
    Size size, {
    required double spacing,
    required Color lineColor,
    required Color dividerColor,
    required double strokeWidth,
  }) {
    final cueWidth = size.width * 0.28;
    final headerBottom = page.margin.top + spacing * 1.5;
    final summaryTop = size.height - page.margin.bottom - spacing * 4;

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = strokeWidth;
    final dividerPaint = Paint()
      ..color = dividerColor
      ..strokeWidth = strokeWidth * 1.3;

    // Horizontal ruled lines in the main notes + cue section.
    for (var y = headerBottom + spacing; y <= summaryTop; y += spacing) {
      canvas.drawLine(
        Offset(page.margin.left * 0.5, y),
        Offset(size.width - page.margin.right * 0.5, y),
        linePaint,
      );
    }

    // Header separator, cue column rule, and summary separator.
    canvas
      ..drawLine(
        Offset(0, headerBottom),
        Offset(size.width, headerBottom),
        dividerPaint,
      )
      ..drawLine(
        Offset(cueWidth, headerBottom),
        Offset(cueWidth, summaryTop),
        dividerPaint,
      )
      ..drawLine(
        Offset(0, summaryTop),
        Offset(size.width, summaryTop),
        dividerPaint,
      );
  }

  @override
  bool shouldRepaint(covariant PageTemplatePainter oldDelegate) {
    return oldDelegate.page.template != page.template ||
        oldDelegate.page.backgroundColorValue != page.backgroundColorValue ||
        oldDelegate.page.rulingSpacing != page.rulingSpacing ||
        oldDelegate.page.width != page.width ||
        oldDelegate.page.height != page.height ||
        oldDelegate.isThumbnail != isThumbnail;
  }
}
