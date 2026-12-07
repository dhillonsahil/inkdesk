import 'package:flutter/gestures.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:stylet/stylet.dart' as stylet;

/// Enhanced [StylusInputAdapter] backed by `stylet`, supplementing Flutter's
/// [PointerEvent] pipeline with native tiltX/tiltY, barrel rotation, and
/// pressure correlation when supported by the host OS/driver.
///
/// Always falls back gracefully to [FlutterPointerStylusAdapter] if `stylet`
/// throws or is unavailable on the current platform/test environment.
final class StyletStylusInputAdapter implements StylusInputAdapter {
  /// Creates a [StyletStylusInputAdapter].
  StyletStylusInputAdapter({
    stylet.Stylet? styletInstance,
    this.fallback = const FlutterPointerStylusAdapter(),
  }) : _stylet = styletInstance;

  final stylet.Stylet? _stylet;

  /// Fallback adapter used when `stylet` is unavailable or fails.
  final StylusInputAdapter fallback;
  bool _disabledDueToError = false;

  @override
  String get adapterName => _disabledDueToError
      ? fallback.adapterName
      : 'Stylet + PointerEvent Adapter';

  @override
  bool get supportsEnhancedTelemetry => !_disabledDueToError;

  @override
  StylusInputSample fromPointerEvent(PointerEvent event) {
    if (_disabledDueToError) {
      return fallback.fromPointerEvent(event);
    }

    try {
      final instance = _stylet ?? stylet.Stylet.instance;
      final motion = instance.convertPointerEvent(event: event);
      final baseSample = fallback.fromPointerEvent(event);

      final pointerKind = switch (motion.tool) {
        stylet.StylusTool.pen => PointerKind.stylus,
        stylet.StylusTool.eraser => PointerKind.eraserTip,
        stylet.StylusTool.unknown => baseSample.pointerKind,
      };

      final pressure = motion.normalizedPressure ?? baseSample.pressure;
      final hasNative =
          baseSample.hasNativePressure ||
          (motion.source != stylet.StyletEventSource.flutter &&
              motion.normalizedPressure != null);

      return StylusInputSample(
        localX: motion.localPosition.dx,
        localY: motion.localPosition.dy,
        phase: baseSample.phase,
        pointerKind: pointerKind,
        pressure: pressure,
        tiltX: motion.tiltX ?? motion.tilt ?? baseSample.tiltX,
        tiltY: motion.tiltY ?? baseSample.tiltY,
        orientation: motion.orientation ?? baseSample.orientation,
        barrelRotation: motion.barrelRotation ?? baseSample.barrelRotation,
        buttons: motion.buttons,
        deviceId: motion.deviceIdentifier ?? baseSample.deviceId,
        timestampMicros: motion.timeStamp.inMicroseconds,
        hasNativePressure: hasNative,
      );
    } on Object {
      // Never let a stylus plugin failure interrupt mouse/touch/fallback drawing.
      _disabledDueToError = true;
      return fallback.fromPointerEvent(event);
    }
  }
}
