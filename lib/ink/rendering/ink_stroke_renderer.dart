import 'dart:math' as math;

import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/smoothing/pressure_curve.dart';
import 'package:material_ui/material_ui.dart';

/// Stateless vector renderer for committed [InkStroke]s and live active
/// stroke buffers on a Flutter [Canvas] in 72-DPI page coordinates.
abstract final class InkStrokeRenderer {
  /// Paints a committed [InkStroke].
  static void paintStroke(Canvas canvas, InkStroke stroke) {
    final points = stroke.smoothedPoints.isNotEmpty
        ? stroke.smoothedPoints
        : stroke.rawPoints;
    if (points.isEmpty) {
      return;
    }

    final config = InkToolConfig(
      colorValue: stroke.colorValue,
      baseWidth: stroke.baseWidth,
      minWidth: stroke.baseWidth * 0.35,
      maxWidth: stroke.baseWidth * 1.65,
      opacity: stroke.opacity,
      pressureBehavior: stroke.toolType == InkToolKind.highlighter
          ? PressureBehavior.fixedWidth
          : _inferBehavior(stroke),
    );

    paintPoints(
      canvas,
      points: points,
      toolKind: stroke.toolType,
      config: config,
      blendModeName: stroke.blendMode,
    );
  }

  /// Paints an arbitrary point sequence using [toolKind] and [config].
  static void paintPoints(
    Canvas canvas, {
    required List<InkPoint> points,
    required InkToolKind toolKind,
    required InkToolConfig config,
    String blendModeName = 'srcOver',
  }) {
    if (points.isEmpty) {
      return;
    }

    final baseColor = Color(config.colorValue);
    final resolvedBlend = toolKind == InkToolKind.highlighter
        ? BlendMode.multiply
        : (blendModeName == 'multiply' ? BlendMode.multiply : BlendMode.srcOver);

    if (toolKind == InkToolKind.highlighter) {
      _paintUniformPath(
        canvas,
        points: points,
        color: baseColor.withValues(alpha: config.opacity.clamp(0.05, 0.95)),
        width: config.baseWidth,
        blendMode: resolvedBlend,
      );
      return;
    }

    if (points.length == 1) {
      final w = PressureCurve.widthForPoint(points.first, config);
      final alpha = PressureCurve.opacityForPoint(points.first, config);
      canvas.drawCircle(
        Offset(points.first.x, points.first.y),
        math.max(0.4, w * 0.5),
        Paint()
          ..color = baseColor.withValues(alpha: alpha)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true
          ..blendMode = resolvedBlend,
      );
      return;
    }

    if (config.pressureBehavior == PressureBehavior.fixedWidth) {
      _paintUniformPath(
        canvas,
        points: points,
        color: baseColor.withValues(alpha: config.opacity.clamp(0.0, 1.0)),
        width: config.baseWidth,
        blendMode: resolvedBlend,
      );
      return;
    }

    if (config.pressureBehavior == PressureBehavior.pressureOpacity) {
      _paintVariableOpacitySegments(
        canvas,
        points: points,
        baseColor: baseColor,
        config: config,
        blendMode: resolvedBlend,
      );
      return;
    }

    _paintVariableWidthRibbon(
      canvas,
      points: points,
      color: baseColor.withValues(alpha: config.opacity.clamp(0.0, 1.0)),
      config: config,
      blendMode: resolvedBlend,
    );
  }

  static PressureBehavior _inferBehavior(InkStroke stroke) {
    final raw = stroke.metadata['pressureBehavior'];
    if (raw is String) {
      return PressureBehavior.values.firstWhere(
        (b) => b.name == raw,
        orElse: () => PressureBehavior.pressureWidth,
      );
    }
    return PressureBehavior.pressureWidth;
  }

  static void _paintUniformPath(
    Canvas canvas, {
    required List<InkPoint> points,
    required Color color,
    required double width,
    required BlendMode blendMode,
  }) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true
      ..blendMode = blendMode;

    if (points.length == 1) {
      canvas.drawCircle(
        Offset(points.first.x, points.first.y),
        width * 0.5,
        Paint()
          ..color = color
          ..style = PaintingStyle.fill
          ..blendMode = blendMode,
      );
      return;
    }

    final path = Path()..moveTo(points.first.x, points.first.y);
    if (points.length == 2) {
      path.lineTo(points[1].x, points[1].y);
    } else {
      for (var i = 1; i < points.length - 1; i++) {
        final curr = points[i];
        final next = points[i + 1];
        final midX = (curr.x + next.x) * 0.5;
        final midY = (curr.y + next.y) * 0.5;
        path.quadraticBezierTo(curr.x, curr.y, midX, midY);
      }
      path.lineTo(points.last.x, points.last.y);
    }
    canvas.drawPath(path, paint);
  }

  static void _paintVariableOpacitySegments(
    Canvas canvas, {
    required List<InkPoint> points,
    required Color baseColor,
    required InkToolConfig config,
    required BlendMode blendMode,
  }) {
    final paint = Paint()
      ..strokeWidth = config.baseWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true
      ..blendMode = blendMode;

    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final alpha = (PressureCurve.opacityForPoint(a, config) +
              PressureCurve.opacityForPoint(b, config)) *
          0.5;
      paint.color = baseColor.withValues(alpha: alpha);
      canvas.drawLine(Offset(a.x, a.y), Offset(b.x, b.y), paint);
    }
  }

  /// Builds a unified closed polygon ribbon for variable-width strokes so
  /// translucent ink never creates dark overlapping dot artifacts.
  static void _paintVariableWidthRibbon(
    Canvas canvas, {
    required List<InkPoint> points,
    required Color color,
    required InkToolConfig config,
    required BlendMode blendMode,
  }) {
    final leftSide = <Offset>[];
    final rightSide = <Offset>[];

    for (var i = 0; i < points.length; i++) {
      final curr = points[i];
      final prev = i > 0 ? points[i - 1] : curr;
      final next = i + 1 < points.length ? points[i + 1] : curr;

      var tx = next.x - prev.x;
      var ty = next.y - prev.y;
      final len = math.sqrt(tx * tx + ty * ty);
      if (len <= 1e-5) {
        tx = 1;
        ty = 0;
      } else {
        tx /= len;
        ty /= len;
      }

      // Perpendicular unit normal.
      final nx = -ty;
      final ny = tx;
      final halfW = math.max(0.35, PressureCurve.widthForPoint(curr, config) * 0.5);

      leftSide.add(Offset(curr.x + nx * halfW, curr.y + ny * halfW));
      rightSide.add(Offset(curr.x - nx * halfW, curr.y - ny * halfW));
    }

    final path = Path()..moveTo(leftSide.first.dx, leftSide.first.dy);
    for (var i = 1; i < leftSide.length; i++) {
      path.lineTo(leftSide[i].dx, leftSide[i].dy);
    }
    for (var i = rightSide.length - 1; i >= 0; i--) {
      path.lineTo(rightSide[i].dx, rightSide[i].dy);
    }
    path.close();

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true
      ..blendMode = blendMode;

    canvas.drawPath(path, fillPaint);

    // Smooth round caps at both ends of the ribbon.
    final startHalf =
        math.max(0.35, PressureCurve.widthForPoint(points.first, config) * 0.5);
    final endHalf =
        math.max(0.35, PressureCurve.widthForPoint(points.last, config) * 0.5);

    canvas
      ..drawCircle(Offset(points.first.x, points.first.y), startHalf, fillPaint)
      ..drawCircle(Offset(points.last.x, points.last.y), endHalf, fillPaint);
  }
}
