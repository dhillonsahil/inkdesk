import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:inkdesk/ink/models/ink_models.dart';

/// Pure vector geometry and hit-testing helpers in page-local coordinates.
abstract final class InkGeometry {
  /// Computes the tight axis-aligned [Rect] enclosing [points], inflated by
  /// `halfStrokeWidth` so hit-testing and dirty-region clipping never clip edges.
  static Rect computeBounds(
    List<InkPoint> points, {
    double strokeWidth = 2,
  }) {
    if (points.isEmpty) {
      return Rect.zero;
    }
    var minX = points.first.x;
    var maxX = points.first.x;
    var minY = points.first.y;
    var maxY = points.first.y;

    for (var i = 1; i < points.length; i++) {
      final pt = points[i];
      if (pt.x < minX) minX = pt.x;
      if (pt.x > maxX) maxX = pt.x;
      if (pt.y < minY) minY = pt.y;
      if (pt.y > maxY) maxY = pt.y;
    }

    final pad = math.max<double>(1, strokeWidth * 0.6);
    return Rect.fromLTRB(minX - pad, minY - pad, maxX + pad, maxY + pad);
  }

  /// Squared Euclidean distance from point `P` to segment `A -> B`.
  static double distanceSquaredPointToSegment(
    Offset p,
    Offset a,
    Offset b,
  ) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final lenSq = dx * dx + dy * dy;
    if (lenSq <= 1e-9) {
      final px = p.dx - a.dx;
      final py = p.dy - a.dy;
      return px * px + py * py;
    }
    final t = (((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / lenSq)
        .clamp(0.0, 1.0);
    final projX = a.dx + t * dx;
    final projY = a.dy + t * dy;
    final distX = p.dx - projX;
    final distY = p.dy - projY;
    return distX * distX + distY * distY;
  }

  /// Returns `true` when any segment of [stroke] intersects a circle centered
  /// at [center] with radius [eraserRadius].
  static bool doesStrokeIntersectCircle(
    InkStroke stroke,
    Offset center,
    double eraserRadius,
  ) {
    final effectiveRadius = eraserRadius + stroke.baseWidth * 0.5;
    if (!stroke.bounds.inflate(eraserRadius).contains(center)) {
      return false;
    }

    final points = stroke.smoothedPoints.isNotEmpty
        ? stroke.smoothedPoints
        : stroke.rawPoints;
    if (points.isEmpty) {
      return false;
    }

    final rSq = effectiveRadius * effectiveRadius;
    if (points.length == 1) {
      final dx = center.dx - points.first.x;
      final dy = center.dy - points.first.y;
      return dx * dx + dy * dy <= rSq;
    }

    for (var i = 0; i < points.length - 1; i++) {
      final a = Offset(points[i].x, points[i].y);
      final b = Offset(points[i + 1].x, points[i + 1].y);
      if (distanceSquaredPointToSegment(center, a, b) <= rSq) {
        return true;
      }
    }
    return false;
  }

  /// Returns `true` when the circle at [center] intersects [bounds].
  static bool doesBoundsIntersectCircle(
    Rect bounds,
    Offset center,
    double radius,
  ) {
    final closestX = center.dx.clamp(bounds.left, bounds.right);
    final closestY = center.dy.clamp(bounds.top, bounds.bottom);
    final dx = center.dx - closestX;
    final dy = center.dy - closestY;
    return dx * dx + dy * dy <= radius * radius;
  }

  /// Constrains [end] relative to [start] cleanly for straight-line mode
  /// (snaps to 15° increments when [snapAngles] is `true`).
  static InkPoint constrainLineEnd(
    InkPoint start,
    InkPoint end, {
    bool snapAngles = false,
  }) {
    if (!snapAngles) {
      return end;
    }
    final dx = end.x - start.x;
    final dy = end.y - start.y;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len <= 1e-6) {
      return end;
    }
    const step = math.pi / 12; // 15-degree increments.
    final angle = (math.atan2(dy, dx) / step).round() * step;
    return end.copyWith(
      x: start.x + len * math.cos(angle),
      y: start.y + len * math.sin(angle),
    );
  }
}
