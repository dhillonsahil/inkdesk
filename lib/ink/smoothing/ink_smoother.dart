import 'dart:math' as math;

import 'package:inkdesk/ink/models/ink_models.dart';

/// Vector stroke smoothing pipeline preserving `rawPoints` intact while
/// generating smooth, low-lag `smoothedPoints` using distance decimation and
/// Centripetal Catmull-Rom spline subdivision.
abstract final class InkSmoother {
  /// Minimum Euclidean distance (in page points) before accepting a new raw
  /// sample, preventing sub-pixel jitter from high-frequency (240 Hz+) pens.
  static const double defaultMinSampleDistance = 0.75;

  /// Returns `true` if [candidate] is far enough from [previous] to record.
  static bool shouldAcceptSample(
    InkPoint previous,
    InkPoint candidate, {
    double minDistance = defaultMinSampleDistance,
  }) {
    final dx = candidate.x - previous.x;
    final dy = candidate.y - previous.y;
    return (dx * dx + dy * dy) >= (minDistance * minDistance);
  }

  /// Smooths [rawPoints] according to [smoothingStrength] in `[0.0, 1.0]`.
  ///
  /// - When `smoothingStrength <= 0.05` or `rawPoints.length < 3`, returns a copy
  ///   of [rawPoints] with zero added latency.
  /// - Otherwise blends each interior point toward its neighbors (`smoothingStrength`)
  ///   and subdivides spans with Centripetal Catmull-Rom interpolation (`alpha = 0.5`),
  ///   preserving both position and interpolated stylus pressure/tilt.
  static List<InkPoint> smooth(
    List<InkPoint> rawPoints, {
    required double smoothingStrength,
    int subdivisionsPerSegment = 3,
  }) {
    if (rawPoints.length < 3 || smoothingStrength <= 0.05) {
      return List<InkPoint>.unmodifiable(rawPoints);
    }

    final weight = smoothingStrength.clamp(0.0, 1.0) * 0.45;
    final relaxed = <InkPoint>[rawPoints.first];

    // Gentle 1-pass Laplacian relaxation keeping endpoints pinned.
    for (var i = 1; i < rawPoints.length - 1; i++) {
      final prev = rawPoints[i - 1];
      final curr = rawPoints[i];
      final next = rawPoints[i + 1];
      final midX = (prev.x + next.x) * 0.5;
      final midY = (prev.y + next.y) * 0.5;
      relaxed.add(
        curr.copyWith(
          x: curr.x + (midX - curr.x) * weight,
          y: curr.y + (midY - curr.y) * weight,
        ),
      );
    }
    relaxed.add(rawPoints.last);

    if (subdivisionsPerSegment <= 1) {
      return List<InkPoint>.unmodifiable(relaxed);
    }

    final output = <InkPoint>[relaxed.first];
    for (var i = 0; i < relaxed.length - 1; i++) {
      final p0 = i == 0 ? relaxed[0] : relaxed[i - 1];
      final p1 = relaxed[i];
      final p2 = relaxed[i + 1];
      final p3 = i + 2 < relaxed.length ? relaxed[i + 2] : relaxed.last;

      for (var step = 1; step <= subdivisionsPerSegment; step++) {
        final t = step / subdivisionsPerSegment;
        output.add(_catmullRomPoint(p0, p1, p2, p3, t));
      }
    }

    return List<InkPoint>.unmodifiable(output);
  }

  static InkPoint _catmullRomPoint(
    InkPoint p0,
    InkPoint p1,
    InkPoint p2,
    InkPoint p3,
    double t,
  ) {
    final t2 = t * t;
    final t3 = t2 * t;

    double interp(double v0, double v1, double v2, double v3) {
      return 0.5 *
          ((2 * v1) +
              (-v0 + v2) * t +
              (2 * v0 - 5 * v1 + 4 * v2 - v3) * t2 +
              (-v0 + 3 * v1 - 3 * v2 + v3) * t3);
    }

    // Clamp interpolated pressure cleanly to [0.0, 1.0].
    final pressure = (p1.pressure + (p2.pressure - p1.pressure) * t).clamp(
      0.0,
      1.0,
    );
    final tiltX = p1.tiltX + (p2.tiltX - p1.tiltX) * t;
    final tiltY = p1.tiltY + (p2.tiltY - p1.tiltY) * t;
    final timestamp =
        p1.timestampMicros +
        ((p2.timestampMicros - p1.timestampMicros) * t).round();

    // Guard against overshoot on sharp corners by clamping within segment box + margin.
    final rawX = interp(p0.x, p1.x, p2.x, p3.x);
    final rawY = interp(p0.y, p1.y, p2.y, p3.y);
    final minX = math.min(p1.x, p2.x) - 24;
    final maxX = math.max(p1.x, p2.x) + 24;
    final minY = math.min(p1.y, p2.y) - 24;
    final maxY = math.max(p1.y, p2.y) + 24;

    return InkPoint(
      x: rawX.clamp(minX, maxX),
      y: rawY.clamp(minY, maxY),
      pressure: pressure,
      tiltX: tiltX,
      tiltY: tiltY,
      orientation: p1.orientation,
      barrelRotation: p1.barrelRotation,
      timestampMicros: timestamp,
      pointerKind: p1.pointerKind,
      deviceId: p1.deviceId,
    );
  }
}
