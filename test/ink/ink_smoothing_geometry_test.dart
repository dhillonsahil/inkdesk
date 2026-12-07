import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/smoothing/ink_geometry.dart';
import 'package:inkdesk/ink/smoothing/ink_smoother.dart';
import 'package:inkdesk/ink/smoothing/pressure_curve.dart';

InkPoint _pt(
  double x,
  double y, {
  double pressure = 0.5,
  PointerKind kind = PointerKind.stylus,
  int time = 1000,
}) {
  return InkPoint(
    x: x,
    y: y,
    pressure: pressure,
    timestampMicros: time,
    pointerKind: kind,
  );
}

void main() {
  group('PressureCurve', () {
    test('maps pressure to width and opacity with non-stylus fallback', () {
      const config = InkToolConfig(
        baseWidth: 3,
        minWidth: 1,
        maxWidth: 9,
        opacity: 0.8,
        pressureBehavior: PressureBehavior.pressureWidthAndOpacity,
      );

      expect(
        PressureCurve.widthForPoint(_pt(0, 0, pressure: 0), config),
        closeTo(1.0, 1e-6),
      );
      expect(
        PressureCurve.widthForPoint(_pt(0, 0, pressure: 1), config),
        closeTo(9.0, 1e-6),
      );
      expect(
        PressureCurve.opacityForPoint(_pt(0, 0, pressure: 1), config),
        closeTo(0.8, 1e-6),
      );
      expect(
        PressureCurve.opacityForPoint(_pt(0, 0, pressure: 0), config),
        closeTo(0.2, 1e-6),
      );

      // Mouse neutral fallback keeps baseWidth and full config opacity.
      final mousePt = _pt(0, 0, kind: PointerKind.mouse);
      expect(PressureCurve.widthForPoint(mousePt, config), 3);
      expect(PressureCurve.opacityForPoint(mousePt, config), 0.8);
    });
  });

  group('InkGeometry', () {
    test('computes bounds and detects stroke intersection for eraser', () {
      final stroke = InkStroke(
        id: 's1',
        pageId: 'p1',
        toolType: InkToolKind.pen,
        colorValue: 0xFF000000,
        baseWidth: 2,
        opacity: 1,
        zOrder: 0,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        rawPoints: <InkPoint>[_pt(10, 10), _pt(110, 10)],
        smoothedPoints: <InkPoint>[_pt(10, 10), _pt(110, 10)],
        bounds: InkGeometry.computeBounds(
          <InkPoint>[_pt(10, 10), _pt(110, 10)],
          strokeWidth: 2,
        ),
      );

      expect(
        InkGeometry.doesStrokeIntersectCircle(stroke, const Offset(60, 14), 6),
        isTrue,
      );
      expect(
        InkGeometry.doesStrokeIntersectCircle(stroke, const Offset(60, 40), 6),
        isFalse,
      );
    });

    test('constrainLineEnd snaps angles to 15-degree increments', () {
      final start = _pt(0, 0);
      final end = _pt(100, 12);
      final snapped = InkGeometry.constrainLineEnd(start, end, snapAngles: true);
      final angle = math.atan2(snapped.y - start.y, snapped.x - start.x);
      expect(angle, closeTo(0, 1e-5));
    });
  });

  group('InkSmoother', () {
    test('decimates sub-pixel samples and preserves rawPoints endpoints', () {
      final p0 = _pt(0, 0);
      final tooClose = _pt(0.2, 0.2);
      final farEnough = _pt(5, 0);

      expect(InkSmoother.shouldAcceptSample(p0, tooClose), isFalse);
      expect(InkSmoother.shouldAcceptSample(p0, farEnough), isTrue);

      final raw = <InkPoint>[
        _pt(0, 0, pressure: 0.2),
        _pt(20, 40, pressure: 0.6),
        _pt(40, 10, pressure: 0.9),
        _pt(70, 30, pressure: 0.4),
      ];
      final rawSnapshot = List<InkPoint>.from(raw);
      final smoothed = InkSmoother.smooth(raw, smoothingStrength: 0.5);

      expect(raw.length, rawSnapshot.length);
      expect(smoothed.length, greaterThan(raw.length));
      expect(smoothed.first.x, closeTo(0, 1e-6));
      expect(smoothed.first.y, closeTo(0, 1e-6));
      expect(smoothed.last.x, closeTo(70, 1e-6));
      expect(smoothed.last.y, closeTo(30, 1e-6));
    });
  });
}
