import 'package:flutter/gestures.dart';
import 'package:inkdesk/ink/models/ink_models.dart';

/// Phase of a pointer/stylus interaction stream.
enum StylusSamplePhase {
  /// Pointer contacted the digitizer surface.
  down,

  /// Pointer moved while down.
  move,

  /// Pointer lifted off the digitizer surface.
  up,

  /// Pointer hovered above the surface without contact.
  hover,

  /// Interaction cancelled by OS or palm rejection.
  cancel,
}

/// Normalized stylus/pointer sample produced by a [StylusInputAdapter].
final class StylusInputSample {
  /// Creates a [StylusInputSample].
  const StylusInputSample({
    required this.localX,
    required this.localY,
    required this.phase,
    required this.pointerKind,
    required this.pressure,
    required this.timestampMicros,
    this.tiltX = 0.0,
    this.tiltY = 0.0,
    this.orientation = 0.0,
    this.barrelRotation = 0.0,
    this.buttons = 0,
    this.deviceId,
    this.hasNativePressure = false,
  });

  /// X coordinate in the receiving widget's local coordinate space.
  final double localX;

  /// Y coordinate in the receiving widget's local coordinate space.
  final double localY;

  /// Event phase.
  final StylusSamplePhase phase;

  /// Classified input pointer kind.
  final PointerKind pointerKind;

  /// Normalized pressure in `[0.0, 1.0]`.
  final double pressure;

  /// X-axis tilt in radians.
  final double tiltX;

  /// Y-axis tilt in radians.
  final double tiltY;

  /// Stylus orientation/azimuth in radians.
  final double orientation;

  /// Barrel rotation in radians.
  final double barrelRotation;

  /// Bitmask of active pointer/stylus barrel buttons.
  final int buttons;

  /// OS/driver device ID when available.
  final int? deviceId;

  /// Timestamp in microseconds.
  final int timestampMicros;

  /// Whether real hardware pressure (beyond constant fallback) was observed.
  final bool hasNativePressure;
}

/// Abstraction over Flutter's [PointerEvent] pipeline and optional packages like
/// `stylet`. If enhanced stylus telemetry is unavailable on a platform, the
/// default [FlutterPointerStylusAdapter] handles all pointer events gracefully.
abstract interface class StylusInputAdapter {
  /// Human-readable name of the active adapter implementation.
  String get adapterName;

  /// Whether enhanced native stylus features (e.g. barrel actions) are active.
  bool get supportsEnhancedTelemetry;

  /// Converts a Flutter [PointerEvent] into a normalized [StylusInputSample].
  StylusInputSample fromPointerEvent(PointerEvent event);
}

/// Default, zero-dependency [StylusInputAdapter] backed by Flutter's native
/// [PointerEvent] stream. Works across Windows, macOS, and Linux even if
/// optional stylus plugins fail to initialize.
final class FlutterPointerStylusAdapter implements StylusInputAdapter {
  /// Creates a [FlutterPointerStylusAdapter].
  const FlutterPointerStylusAdapter();

  @override
  String get adapterName => 'Flutter PointerEvent Adapter';

  @override
  bool get supportsEnhancedTelemetry => false;

  @override
  StylusInputSample fromPointerEvent(PointerEvent event) {
    final phase = switch (event) {
      PointerDownEvent() => StylusSamplePhase.down,
      PointerMoveEvent() => StylusSamplePhase.move,
      PointerUpEvent() => StylusSamplePhase.up,
      PointerHoverEvent() => StylusSamplePhase.hover,
      PointerCancelEvent() => StylusSamplePhase.cancel,
      _ => StylusSamplePhase.move,
    };

    final pointerKind = switch (event.kind) {
      PointerDeviceKind.stylus => PointerKind.stylus,
      PointerDeviceKind.invertedStylus => PointerKind.eraserTip,
      PointerDeviceKind.touch => PointerKind.touch,
      PointerDeviceKind.mouse => PointerKind.mouse,
      PointerDeviceKind.trackpad => PointerKind.trackpad,
      PointerDeviceKind.unknown => PointerKind.unknown,
    };

    final hasPressureRange = event.pressureMax > event.pressureMin;
    final normalizedPressure = hasPressureRange
        ? ((event.pressure - event.pressureMin) /
                (event.pressureMax - event.pressureMin))
            .clamp(0.0, 1.0)
        : (phase == StylusSamplePhase.up ? 0.0 : 0.5);

    return StylusInputSample(
      localX: event.localPosition.dx,
      localY: event.localPosition.dy,
      phase: phase,
      pointerKind: pointerKind,
      pressure: normalizedPressure,
      tiltX: event.tilt,
      orientation: event.orientation,
      buttons: event.buttons,
      deviceId: event.device,
      timestampMicros: event.timeStamp.inMicroseconds,
      hasNativePressure:
          hasPressureRange &&
          (pointerKind == PointerKind.stylus ||
              pointerKind == PointerKind.eraserTip),
    );
  }
}
