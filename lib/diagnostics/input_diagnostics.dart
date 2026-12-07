import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/ink/models/ink_models.dart';

/// Live telemetry snapshot exposed in Settings -> Pen & Wacom and optional
/// debug performance overlays.
@immutable
final class InputDiagnosticsSnapshot {
  /// Creates an [InputDiagnosticsSnapshot].
  const InputDiagnosticsSnapshot({
    this.adapterName = 'Flutter PointerEvent Adapter',
    this.supportsEnhancedTelemetry = false,
    this.pointerKind = PointerKind.unknown,
    this.pressure = 0,
    this.hasNativePressure = false,
    this.tiltX = 0,
    this.tiltY = 0,
    this.orientation = 0,
    this.barrelRotation = 0,
    this.buttons = 0,
    this.deviceId,
    this.eventsPerSecond = 0,
    this.activeStrokePoints = 0,
    this.wasPalmRejected = false,
  });

  /// Active [StylusInputAdapter.adapterName].
  final String adapterName;

  /// Whether enhanced telemetry (e.g. `stylet`) is enabled.
  final bool supportsEnhancedTelemetry;

  /// Latest classified pointer device kind.
  final PointerKind pointerKind;

  /// Normalized tip pressure `[0.0, 1.0]`.
  final double pressure;

  /// True when hardware reported real stylus pressure.
  final bool hasNativePressure;

  /// X tilt in radians.
  final double tiltX;

  /// Y tilt in radians.
  final double tiltY;

  /// Orientation/azimuth in radians.
  final double orientation;

  /// Barrel rotation in radians.
  final double barrelRotation;

  /// Raw button bitmask.
  final int buttons;

  /// Device ID if exposed by OS.
  final int? deviceId;

  /// Rolling input stream rate in Hz.
  final int eventsPerSecond;

  /// Point count in the active in-progress stroke.
  final int activeStrokePoints;

  /// True when the last touch sample was suppressed by palm rejection.
  final bool wasPalmRejected;

  /// Returns a copy with updated properties.
  InputDiagnosticsSnapshot copyWith({
    String? adapterName,
    bool? supportsEnhancedTelemetry,
    PointerKind? pointerKind,
    double? pressure,
    bool? hasNativePressure,
    double? tiltX,
    double? tiltY,
    double? orientation,
    double? barrelRotation,
    int? buttons,
    int? deviceId,
    int? eventsPerSecond,
    int? activeStrokePoints,
    bool? wasPalmRejected,
  }) {
    return InputDiagnosticsSnapshot(
      adapterName: adapterName ?? this.adapterName,
      supportsEnhancedTelemetry:
          supportsEnhancedTelemetry ?? this.supportsEnhancedTelemetry,
      pointerKind: pointerKind ?? this.pointerKind,
      pressure: pressure ?? this.pressure,
      hasNativePressure: hasNativePressure ?? this.hasNativePressure,
      tiltX: tiltX ?? this.tiltX,
      tiltY: tiltY ?? this.tiltY,
      orientation: orientation ?? this.orientation,
      barrelRotation: barrelRotation ?? this.barrelRotation,
      buttons: buttons ?? this.buttons,
      deviceId: deviceId ?? this.deviceId,
      eventsPerSecond: eventsPerSecond ?? this.eventsPerSecond,
      activeStrokePoints: activeStrokePoints ?? this.activeStrokePoints,
      wasPalmRejected: wasPalmRejected ?? this.wasPalmRejected,
    );
  }
}

/// Low-overhead tracker computing rolling input Hz and notifying diagnostics UI
/// at most every ~120 ms so live stylus drawing never stalls.
final class InputDiagnosticsNotifier extends Notifier<InputDiagnosticsSnapshot> {
  final List<int> _recentEventMicros = <int>[];
  int _lastPublishMicros = 0;

  @override
  InputDiagnosticsSnapshot build() => const InputDiagnosticsSnapshot();

  /// Records a pointer sample and throttles state broadcasts to ~8 Hz for UI.
  void recordSample(
    StylusInputSample sample, {
    required String adapterName,
    required bool supportsEnhancedTelemetry,
    required int activeStrokePoints,
    required bool wasPalmRejected,
  }) {
    final nowMicros = sample.timestampMicros > 0
        ? sample.timestampMicros
        : DateTime.now().microsecondsSinceEpoch;

    _recentEventMicros.add(nowMicros);
    final cutoff = nowMicros - 1000000;
    while (_recentEventMicros.isNotEmpty && _recentEventMicros.first < cutoff) {
      _recentEventMicros.removeAt(0);
    }

    if (nowMicros - _lastPublishMicros < 120000 &&
        sample.phase == StylusSamplePhase.move) {
      return;
    }
    _lastPublishMicros = nowMicros;

    state = InputDiagnosticsSnapshot(
      adapterName: adapterName,
      supportsEnhancedTelemetry: supportsEnhancedTelemetry,
      pointerKind: sample.pointerKind,
      pressure: sample.pressure,
      hasNativePressure: sample.hasNativePressure,
      tiltX: sample.tiltX,
      tiltY: sample.tiltY,
      orientation: sample.orientation,
      barrelRotation: sample.barrelRotation,
      buttons: sample.buttons,
      deviceId: sample.deviceId,
      eventsPerSecond: _recentEventMicros.length,
      activeStrokePoints: activeStrokePoints,
      wasPalmRejected: wasPalmRejected,
    );
  }
}

/// Riverpod provider for [InputDiagnosticsNotifier].
final inputDiagnosticsProvider =
    NotifierProvider<InputDiagnosticsNotifier, InputDiagnosticsSnapshot>(
  InputDiagnosticsNotifier.new,
);
