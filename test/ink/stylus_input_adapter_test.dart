import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/ink/models/ink_models.dart';

void main() {
  group('FlutterPointerStylusAdapter', () {
    const adapter = FlutterPointerStylusAdapter();

    test('extracts normalized pressure and tilt from stylus events', () {
      const event = PointerMoveEvent(
        position: Offset(120, 240),
        kind: PointerDeviceKind.stylus,
        pressure: 0.75,
        pressureMin: 0,
        tilt: 0.35,
        orientation: 1.1,
        device: 42,
      );

      final sample = adapter.fromPointerEvent(event);
      expect(sample.pointerKind, PointerKind.stylus);
      expect(sample.phase, StylusSamplePhase.move);
      expect(sample.pressure, closeTo(0.75, 1e-6));
      expect(sample.tiltX, closeTo(0.35, 1e-6));
      expect(sample.orientation, closeTo(1.1, 1e-6));
      expect(sample.deviceId, 42);
      expect(sample.hasNativePressure, isTrue);
    });

    test('maps inverted stylus to eraserTip and mouse pressure to fallback', () {
      const eraserEvent = PointerDownEvent(
        position: Offset(10, 20),
        kind: PointerDeviceKind.invertedStylus,
        pressure: 0.5,
      );
      const mouseEvent = PointerDownEvent(
        position: Offset(50, 60),
        kind: PointerDeviceKind.mouse,
        pressureMin: 1,
      );

      final eraserSample = adapter.fromPointerEvent(eraserEvent);
      final mouseSample = adapter.fromPointerEvent(mouseEvent);

      expect(eraserSample.pointerKind, PointerKind.eraserTip);
      expect(mouseSample.pointerKind, PointerKind.mouse);
      expect(mouseSample.pressure, 0.5);
      expect(mouseSample.hasNativePressure, isFalse);
    });
  });
}
