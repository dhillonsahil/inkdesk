import 'dart:math' as math;

import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:material_ui/material_ui.dart';

/// Stateless vector renderer for [ShapeAnnotation] and [TextAnnotation] objects
/// in 72-DPI page coordinates.
abstract final class ObjectAnnotationRenderer {
  /// Paints a [ShapeAnnotation] with optional fill, stroke, and rotation.
  static void paintShape(Canvas canvas, ShapeAnnotation shape) {
    final bounds = shape.bounds;
    if (bounds.isEmpty && shape.vertices.isEmpty) {
      return;
    }

    canvas.save();
    if (shape.rotationRadians.abs() > 1e-4) {
      canvas
        ..translate(bounds.center.dx, bounds.center.dy)
        ..rotate(shape.rotationRadians)
        ..translate(-bounds.center.dx, -bounds.center.dy);
    }

    final strokePaint = Paint()
      ..color = Color(shape.strokeColorValue)
          .withValues(alpha: shape.opacity.clamp(0.05, 1.0))
      ..strokeWidth = shape.strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final fillPaint = shape.fillColorValue != null && shape.fillOpacity > 0
        ? (Paint()
          ..color = Color(shape.fillColorValue!)
              .withValues(alpha: (shape.fillOpacity * shape.opacity).clamp(0, 1))
          ..style = PaintingStyle.fill
          ..isAntiAlias = true)
        : null;

    switch (shape.shapeKind) {
      case ShapeKind.rectangle:
        if (fillPaint != null) {
          canvas.drawRect(bounds, fillPaint);
        }
        canvas.drawRect(bounds, strokePaint);
      case ShapeKind.ellipse:
        if (fillPaint != null) {
          canvas.drawOval(bounds, fillPaint);
        }
        canvas.drawOval(bounds, strokePaint);
      case ShapeKind.line:
        final p1 = shape.vertices.length >= 2
            ? Offset(shape.vertices.first.x, shape.vertices.first.y)
            : bounds.topLeft;
        final p2 = shape.vertices.length >= 2
            ? Offset(shape.vertices.last.x, shape.vertices.last.y)
            : bounds.bottomRight;
        canvas.drawLine(p1, p2, strokePaint);
      case ShapeKind.arrow:
        final p1 = shape.vertices.length >= 2
            ? Offset(shape.vertices.first.x, shape.vertices.first.y)
            : bounds.topLeft;
        final p2 = shape.vertices.length >= 2
            ? Offset(shape.vertices.last.x, shape.vertices.last.y)
            : bounds.bottomRight;
        _paintArrow(canvas, p1, p2, strokePaint);
      case ShapeKind.polygon:
        final polyPath = _buildPolygonPath(bounds, sides: 6);
        if (fillPaint != null) {
          canvas.drawPath(polyPath, fillPaint);
        }
        canvas.drawPath(polyPath, strokePaint);
      case ShapeKind.freeform:
        if (shape.vertices.length >= 2) {
          final freePath = Path()
            ..moveTo(shape.vertices.first.x, shape.vertices.first.y);
          for (var i = 1; i < shape.vertices.length; i++) {
            freePath.lineTo(shape.vertices[i].x, shape.vertices[i].y);
          }
          freePath.close();
          if (fillPaint != null) {
            canvas.drawPath(freePath, fillPaint);
          }
          canvas.drawPath(freePath, strokePaint);
        }
    }

    canvas.restore();
  }

  /// Paints a [TextAnnotation] box with background, alignment, and styling.
  static void paintText(Canvas canvas, TextAnnotation textBox) {
    final bounds = textBox.bounds;
    canvas.save();
    if (textBox.rotationRadians.abs() > 1e-4) {
      canvas
        ..translate(bounds.center.dx, bounds.center.dy)
        ..rotate(textBox.rotationRadians)
        ..translate(-bounds.center.dx, -bounds.center.dy);
    }

    if (textBox.backgroundColorValue != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(bounds, const Radius.circular(4)),
        Paint()
          ..color = Color(textBox.backgroundColorValue!)
              .withValues(alpha: textBox.opacity.clamp(0.05, 1.0)),
      );
    }

    final align = switch (textBox.alignment) {
      TextBoxAlignment.left => TextAlign.left,
      TextBoxAlignment.center => TextAlign.center,
      TextBoxAlignment.right => TextAlign.right,
    };

    final painter = TextPainter(
      text: TextSpan(
        text: textBox.text,
        style: TextStyle(
          fontFamily: textBox.fontFamily,
          fontSize: textBox.fontSize,
          color: Color(textBox.colorValue)
              .withValues(alpha: textBox.opacity.clamp(0.05, 1.0)),
          fontWeight: textBox.isBold ? FontWeight.w700 : FontWeight.w400,
          fontStyle: textBox.isItalic ? FontStyle.italic : FontStyle.normal,
          decoration: textBox.isUnderline
              ? TextDecoration.underline
              : TextDecoration.none,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(12, bounds.width - 12));

    final dx = switch (textBox.alignment) {
      TextBoxAlignment.left => bounds.left + 6,
      TextBoxAlignment.center =>
        bounds.left + math.max(6, (bounds.width - painter.width) * 0.5),
      TextBoxAlignment.right =>
        bounds.right - painter.width - 6,
    };

    painter
      ..paint(canvas, Offset(dx, bounds.top + 6))
      ..dispose();
    canvas.restore();
  }

  static void _paintArrow(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint,
  ) {
    canvas.drawLine(start, end, paint);
    final angle = math.atan2(end.dy - start.dy, end.dx - start.dx);
    final headLen = math.max<double>(10, paint.strokeWidth * 4.2);
    const spread = math.pi / 6;

    final leftWing = Offset(
      end.dx - headLen * math.cos(angle - spread),
      end.dy - headLen * math.sin(angle - spread),
    );
    final rightWing = Offset(
      end.dx - headLen * math.cos(angle + spread),
      end.dy - headLen * math.sin(angle + spread),
    );

    canvas
      ..drawLine(end, leftWing, paint)
      ..drawLine(end, rightWing, paint);
  }

  static Path _buildPolygonPath(Rect bounds, {required int sides}) {
    final cx = bounds.center.dx;
    final cy = bounds.center.dy;
    final rx = bounds.width * 0.5;
    final ry = bounds.height * 0.5;
    final path = Path();
    for (var i = 0; i < sides; i++) {
      final angle = -math.pi / 2 + (2 * math.pi * i / sides);
      final x = cx + rx * math.cos(angle);
      final y = cy + ry * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }
}
