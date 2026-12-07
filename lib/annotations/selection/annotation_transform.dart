import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/smoothing/ink_geometry.dart';

/// Pure geometry and immutable transform helpers for selecting, hit-testing,
/// moving, scaling, rotating, recoloring, and duplicating annotations.
abstract final class AnnotationTransformMath {
  /// Computes the tight union [Rect] covering all [annotations].
  static Rect computeSelectionBounds(List<AnnotationObject> annotations) {
    if (annotations.isEmpty) {
      return Rect.zero;
    }
    var bounds = annotations.first.bounds;
    for (var i = 1; i < annotations.length; i++) {
      bounds = bounds.expandToInclude(annotations[i].bounds);
    }
    return bounds;
  }

  /// Hit-tests a single annotation at [pagePos] (topmost z-order wins).
  static AnnotationObject? hitTestTopmost(
    List<AnnotationObject> annotations,
    Offset pagePos, {
    double hitRadius = 8,
  }) {
    final sorted = List<AnnotationObject>.from(annotations)
      ..sort((a, b) => a.zOrder.compareTo(b.zOrder));
    for (var i = sorted.length - 1; i >= 0; i--) {
      final obj = sorted[i];
      switch (obj) {
        case StrokeAnnotation(:final stroke):
          if (InkGeometry.doesStrokeIntersectCircle(stroke, pagePos, hitRadius)) {
            return obj;
          }
        case TextAnnotation() || ShapeAnnotation() || ImageAnnotation():
          if (obj.bounds.inflate(hitRadius * 0.5).contains(pagePos)) {
            return obj;
          }
      }
    }
    return null;
  }

  /// Returns `true` when [obj] intersects [selectionRect].
  static bool isAnnotationInRect(AnnotationObject obj, Rect selectionRect) {
    if (!obj.bounds.overlaps(selectionRect)) {
      return false;
    }
    if (obj case StrokeAnnotation(:final stroke)) {
      final pts = stroke.smoothedPoints.isNotEmpty
          ? stroke.smoothedPoints
          : stroke.rawPoints;
      if (pts.isEmpty) {
        return true;
      }
      return pts.any((pt) => selectionRect.contains(Offset(pt.x, pt.y)));
    }
    return true;
  }

  /// Ray-casting point-in-polygon check for freehand lasso selection.
  static bool isPointInPolygon(Offset point, List<Offset> polygon) {
    if (polygon.length < 3) {
      return false;
    }
    var inside = false;
    var j = polygon.length - 1;
    for (var i = 0; i < polygon.length; i++) {
      final xi = polygon[i].dx;
      final yi = polygon[i].dy;
      final xj = polygon[j].dx;
      final yj = polygon[j].dy;

      final intersect = ((yi > point.dy) != (yj > point.dy)) &&
          (point.dx <
              (xj - xi) * (point.dy - yi) / ((yj - yi) == 0 ? 1e-9 : (yj - yi)) +
                  xi);
      if (intersect) {
        inside = !inside;
      }
      j = i;
    }
    return inside;
  }

  /// Returns `true` when [obj] falls inside [lassoPolygon].
  static bool isAnnotationInLasso(
    AnnotationObject obj,
    List<Offset> lassoPolygon,
  ) {
    if (lassoPolygon.length < 3) {
      return false;
    }
    if (obj case StrokeAnnotation(:final stroke)) {
      final pts = stroke.smoothedPoints.isNotEmpty
          ? stroke.smoothedPoints
          : stroke.rawPoints;
      return pts.any((pt) => isPointInPolygon(Offset(pt.x, pt.y), lassoPolygon));
    }
    final b = obj.bounds;
    return isPointInPolygon(b.center, lassoPolygon) ||
        isPointInPolygon(b.topLeft, lassoPolygon) ||
        isPointInPolygon(b.topRight, lassoPolygon) ||
        isPointInPolygon(b.bottomLeft, lassoPolygon) ||
        isPointInPolygon(b.bottomRight, lassoPolygon);
  }

  /// Translates [obj] by [delta] in page coordinates.
  static AnnotationObject translate(AnnotationObject obj, Offset delta) {
    final now = DateTime.now().toUtc();
    return switch (obj) {
      StrokeAnnotation(:final stroke) => StrokeAnnotation(
          stroke: stroke.copyWith(
            updatedAt: now,
            rawPoints: stroke.rawPoints
                .map((p) => p.copyWith(x: p.x + delta.dx, y: p.y + delta.dy))
                .toList(),
            smoothedPoints: stroke.smoothedPoints
                .map((p) => p.copyWith(x: p.x + delta.dx, y: p.y + delta.dy))
                .toList(),
            bounds: stroke.bounds.shift(delta),
          ),
        ),
      TextAnnotation() => obj.copyWith(
          bounds: obj.bounds.shift(delta),
          updatedAt: now,
        ),
      ShapeAnnotation() => obj.copyWith(
          bounds: obj.bounds.shift(delta),
          vertices: obj.vertices
              .map((v) => v.copyWith(x: v.x + delta.dx, y: v.y + delta.dy))
              .toList(),
          updatedAt: now,
        ),
      ImageAnnotation() => obj.copyWith(
          bounds: obj.bounds.shift(delta),
          updatedAt: now,
        ),
    };
  }

  /// Scales [obj] proportionally from [oldGroupBounds] to [newGroupBounds].
  static AnnotationObject scale(
    AnnotationObject obj, {
    required Rect oldGroupBounds,
    required Rect newGroupBounds,
  }) {
    final oldW = math.max<double>(1, oldGroupBounds.width);
    final oldH = math.max<double>(1, oldGroupBounds.height);
    final sx = newGroupBounds.width / oldW;
    final sy = newGroupBounds.height / oldH;
    final now = DateTime.now().toUtc();

    double mapX(double x) =>
        newGroupBounds.left + (x - oldGroupBounds.left) * sx;
    double mapY(double y) =>
        newGroupBounds.top + (y - oldGroupBounds.top) * sy;
    Rect mapRect(Rect r) => Rect.fromLTRB(
          mapX(r.left),
          mapY(r.top),
          mapX(r.right),
          mapY(r.bottom),
        );

    return switch (obj) {
      StrokeAnnotation(:final stroke) => () {
          final raw = stroke.rawPoints
              .map((p) => p.copyWith(x: mapX(p.x), y: mapY(p.y)))
              .toList();
          final smoothed = stroke.smoothedPoints
              .map((p) => p.copyWith(x: mapX(p.x), y: mapY(p.y)))
              .toList();
          final nextWidth =
              (stroke.baseWidth * ((sx.abs() + sy.abs()) * 0.5)).clamp(
            0.5,
            64.0,
          );
          return StrokeAnnotation(
            stroke: stroke.copyWith(
              baseWidth: nextWidth,
              rawPoints: raw,
              smoothedPoints: smoothed,
              bounds: InkGeometry.computeBounds(
                smoothed.isNotEmpty ? smoothed : raw,
                strokeWidth: nextWidth,
              ),
              updatedAt: now,
            ),
          );
        }(),
      TextAnnotation() => obj.copyWith(
          bounds: mapRect(obj.bounds),
          updatedAt: now,
        ),
      ShapeAnnotation() => obj.copyWith(
          bounds: mapRect(obj.bounds),
          vertices: obj.vertices
              .map((v) => v.copyWith(x: mapX(v.x), y: mapY(v.y)))
              .toList(),
          updatedAt: now,
        ),
      ImageAnnotation() => obj.copyWith(
          bounds: mapRect(obj.bounds),
          updatedAt: now,
        ),
    };
  }

  /// Rotates [obj] around [pivot] by [deltaRadians].
  static AnnotationObject rotate(
    AnnotationObject obj, {
    required Offset pivot,
    required double deltaRadians,
  }) {
    final cosA = math.cos(deltaRadians);
    final sinA = math.sin(deltaRadians);
    final now = DateTime.now().toUtc();

    InkPoint rotPt(InkPoint pt) {
      final dx = pt.x - pivot.dx;
      final dy = pt.y - pivot.dy;
      return pt.copyWith(
        x: pivot.dx + dx * cosA - dy * sinA,
        y: pivot.dy + dx * sinA + dy * cosA,
      );
    }

    return switch (obj) {
      StrokeAnnotation(:final stroke) => () {
          final raw = stroke.rawPoints.map(rotPt).toList();
          final smoothed = stroke.smoothedPoints.map(rotPt).toList();
          return StrokeAnnotation(
            stroke: stroke.copyWith(
              rawPoints: raw,
              smoothedPoints: smoothed,
              bounds: InkGeometry.computeBounds(
                smoothed.isNotEmpty ? smoothed : raw,
                strokeWidth: stroke.baseWidth,
              ),
              updatedAt: now,
            ),
          );
        }(),
      TextAnnotation() => obj.copyWith(
          rotationRadians: obj.rotationRadians + deltaRadians,
          updatedAt: now,
        ),
      ShapeAnnotation() => obj.copyWith(
          rotationRadians: obj.rotationRadians + deltaRadians,
          vertices: obj.vertices.map(rotPt).toList(),
          updatedAt: now,
        ),
      ImageAnnotation() => obj.copyWith(
          rotationRadians: obj.rotationRadians + deltaRadians,
          updatedAt: now,
        ),
    };
  }

  /// Updates color, opacity, or stroke width on [obj].
  static AnnotationObject restyle(
    AnnotationObject obj, {
    int? colorValue,
    double? opacity,
    double? baseWidth,
  }) {
    final now = DateTime.now().toUtc();
    return switch (obj) {
      StrokeAnnotation(:final stroke) => StrokeAnnotation(
          stroke: stroke.copyWith(
            colorValue: colorValue ?? stroke.colorValue,
            opacity: opacity ?? stroke.opacity,
            baseWidth: baseWidth ?? stroke.baseWidth,
            updatedAt: now,
          ),
        ),
      TextAnnotation() => obj.copyWith(
          colorValue: colorValue ?? obj.colorValue,
          opacity: opacity ?? obj.opacity,
          updatedAt: now,
        ),
      ShapeAnnotation() => obj.copyWith(
          strokeColorValue: colorValue ?? obj.strokeColorValue,
          opacity: opacity ?? obj.opacity,
          strokeWidth: baseWidth ?? obj.strokeWidth,
          updatedAt: now,
        ),
      ImageAnnotation() => obj.copyWith(
          opacity: opacity ?? obj.opacity,
          updatedAt: now,
        ),
    };
  }

  /// Clones [items] with fresh IDs, optional `targetPageId`, [offset], and
  /// ascending `zOrder` starting at [startZOrder].
  static List<AnnotationObject> cloneWithNewIds(
    List<AnnotationObject> items,
    IdGenerator ids, {
    String? targetPageId,
    Offset offset = const Offset(16, 16),
    int startZOrder = 0,
  }) {
    final now = DateTime.now().toUtc();
    var z = startZOrder;
    return <AnnotationObject>[
      for (final item in items)
        switch (translate(item, offset)) {
          StrokeAnnotation(:final stroke) => StrokeAnnotation(
              stroke: stroke.copyWith(
                id: ids.nextId(),
                pageId: targetPageId ?? stroke.pageId,
                zOrder: z++,
                createdAt: now,
                updatedAt: now,
              ),
            ),
          TextAnnotation() => (translate(item, offset) as TextAnnotation)
              .copyWith(
                id: ids.nextId(),
                pageId: targetPageId ?? item.pageId,
                zOrder: z++,
                createdAt: now,
                updatedAt: now,
              ),
          ShapeAnnotation() => (translate(item, offset) as ShapeAnnotation)
              .copyWith(
                id: ids.nextId(),
                pageId: targetPageId ?? item.pageId,
                zOrder: z++,
                createdAt: now,
                updatedAt: now,
              ),
          ImageAnnotation() => (translate(item, offset) as ImageAnnotation)
              .copyWith(
                id: ids.nextId(),
                pageId: targetPageId ?? item.pageId,
                zOrder: z++,
                createdAt: now,
                updatedAt: now,
              ),
        },
    ];
  }
}
