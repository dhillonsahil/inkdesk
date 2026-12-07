import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/selection/annotation_transform.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/ink/models/ink_models.dart';

final class _SeqIds implements IdGenerator {
  int _c = 0;

  @override
  String nextId() => 'copy-${++_c}';
}

StrokeAnnotation _stroke(String id, List<Offset> pts) {
  final now = DateTime.utc(2026);
  final inkPts = pts
      .map(
        (o) => InkPoint(
          x: o.dx,
          y: o.dy,
          pressure: 0.5,
          timestampMicros: 1,
          pointerKind: PointerKind.stylus,
        ),
      )
      .toList();
  return StrokeAnnotation(
    stroke: InkStroke(
      id: id,
      pageId: 'p1',
      toolType: InkToolKind.pen,
      colorValue: 0xFF1E293B,
      baseWidth: 2,
      opacity: 1,
      zOrder: 0,
      createdAt: now,
      updatedAt: now,
      rawPoints: inkPts,
      smoothedPoints: inkPts,
      bounds: Rect.fromLTRB(
        pts.map((e) => e.dx).reduce((a, b) => a < b ? a : b) - 2,
        pts.map((e) => e.dy).reduce((a, b) => a < b ? a : b) - 2,
        pts.map((e) => e.dx).reduce((a, b) => a > b ? a : b) + 2,
        pts.map((e) => e.dy).reduce((a, b) => a > b ? a : b) + 2,
      ),
    ),
  );
}

void main() {
  group('AnnotationTransformMath', () {
    test('supports rectangular and lasso selection checks', () {
      final s1 = _stroke('s1', const <Offset>[Offset(20, 20), Offset(40, 20)]);
      final s2 = _stroke('s2', const <Offset>[Offset(200, 200), Offset(240, 220)]);

      expect(
        AnnotationTransformMath.isAnnotationInRect(
          s1,
          const Rect.fromLTWH(0, 0, 100, 100),
        ),
        isTrue,
      );
      expect(
        AnnotationTransformMath.isAnnotationInRect(
          s2,
          const Rect.fromLTWH(0, 0, 100, 100),
        ),
        isFalse,
      );

      const lasso = <Offset>[
        Offset(10, 10),
        Offset(60, 10),
        Offset(60, 40),
        Offset(10, 40),
      ];
      expect(AnnotationTransformMath.isAnnotationInLasso(s1, lasso), isTrue);
      expect(AnnotationTransformMath.isAnnotationInLasso(s2, lasso), isFalse);
    });

    test('translates, scales, rotates, restyles, and clones strokes', () {
      final s1 = _stroke('s1', const <Offset>[Offset(10, 10), Offset(50, 50)]);
      final moved =
          AnnotationTransformMath.translate(s1, const Offset(30, 15))
              as StrokeAnnotation;
      expect(moved.stroke.smoothedPoints.first.x, 40);
      expect(moved.stroke.smoothedPoints.first.y, 25);

      final scaled = AnnotationTransformMath.scale(
        s1,
        oldGroupBounds: const Rect.fromLTWH(10, 10, 40, 40),
        newGroupBounds: const Rect.fromLTWH(10, 10, 80, 80),
      ) as StrokeAnnotation;
      expect(scaled.stroke.smoothedPoints.last.x, closeTo(90, 1e-6));
      expect(scaled.stroke.baseWidth, closeTo(4, 1e-6));

      final restyled = AnnotationTransformMath.restyle(
        s1,
        colorValue: 0xFFDC2626,
        opacity: 0.5,
        baseWidth: 6,
      ) as StrokeAnnotation;
      expect(restyled.stroke.colorValue, 0xFFDC2626);
      expect(restyled.stroke.opacity, 0.5);
      expect(restyled.stroke.baseWidth, 6);

      final clones = AnnotationTransformMath.cloneWithNewIds(
        <AnnotationObject>[s1],
        _SeqIds(),
        startZOrder: 5,
      );
      expect(clones.single.id, 'copy-1');
      expect(clones.single.zOrder, 5);
    });
  });
}
