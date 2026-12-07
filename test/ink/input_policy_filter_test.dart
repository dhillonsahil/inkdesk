import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/ink/input/input_policy_filter.dart';
import 'package:inkdesk/ink/input/stylet_stylus_adapter.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:mocktail/mocktail.dart';
import 'package:stylet/stylet.dart' as stylet;

StylusInputSample _sample(
  PointerKind kind, {
  StylusSamplePhase phase = StylusSamplePhase.down,
  int timeMicros = 1000000,
}) {
  return StylusInputSample(
    localX: 50,
    localY: 50,
    phase: phase,
    pointerKind: kind,
    pressure: 0.6,
    timestampMicros: timeMicros,
  );
}

final class _MockStylet extends Mock implements stylet.Stylet {}

void main() {
  group('InputPolicyFilter', () {
    test('suppresses palm touch during active stylus and cooldown', () {
      final filter = InputPolicyFilter();

      expect(
        filter.evaluate(
          _sample(PointerKind.stylus, phase: StylusSamplePhase.hover),
          policy: InputPolicy.penMouseAndTouch,
          palmRejectionEnabled: true,
        ),
        PointerAcceptance.allowDrawing,
      );

      // Palm touch 100ms later is suppressed.
      expect(
        filter.evaluate(
          _sample(PointerKind.touch, timeMicros: 1100000),
          policy: InputPolicy.penMouseAndTouch,
          palmRejectionEnabled: true,
        ),
        PointerAcceptance.ignore,
      );

      // Stylus lifts at 1200ms; touch 100ms later still suppressed by cooldown.
      filter.evaluate(
        _sample(
          PointerKind.stylus,
          phase: StylusSamplePhase.up,
          timeMicros: 1200000,
        ),
        policy: InputPolicy.penMouseAndTouch,
        palmRejectionEnabled: true,
      );
      expect(
        filter.evaluate(
          _sample(PointerKind.touch, timeMicros: 1300000),
          policy: InputPolicy.penMouseAndTouch,
          palmRejectionEnabled: true,
        ),
        PointerAcceptance.ignore,
      );

      // After cooldown (600ms > 450ms), touch drawing is permitted again.
      expect(
        filter.evaluate(
          _sample(PointerKind.touch, timeMicros: 1800000),
          policy: InputPolicy.penMouseAndTouch,
          palmRejectionEnabled: true,
        ),
        PointerAcceptance.allowDrawing,
      );
    });

    test('enforces penOnly, touchPanZoomOnly, and disabled palm rejection', () {
      final filter = InputPolicyFilter();

      expect(
        filter.evaluate(
          _sample(PointerKind.mouse),
          policy: InputPolicy.penOnly,
          palmRejectionEnabled: true,
        ),
        PointerAcceptance.ignore,
      );

      expect(
        filter.evaluate(
          _sample(PointerKind.touch),
          policy: InputPolicy.touchPanZoomOnly,
          palmRejectionEnabled: true,
        ),
        PointerAcceptance.allowPanZoomOnly,
      );

      // When palm rejection is disabled, touch is allowed even right after stylus.
      filter.evaluate(
        _sample(PointerKind.stylus),
        policy: InputPolicy.penMouseAndTouch,
        palmRejectionEnabled: false,
      );
      expect(
        filter.evaluate(
          _sample(PointerKind.touch, timeMicros: 1005000),
          policy: InputPolicy.penMouseAndTouch,
          palmRejectionEnabled: false,
        ),
        PointerAcceptance.allowDrawing,
      );
    });
  });

  group('StyletStylusInputAdapter', () {
    test('falls back cleanly to FlutterPointerStylusAdapter on native error', () {
      const event = PointerDownEvent(
        position: Offset(25, 45),
        kind: PointerDeviceKind.mouse,
      );
      final mockStylet = _MockStylet();
      when(() => mockStylet.convertPointerEvent(event: event))
          .thenThrow(StateError('Simulated native stylus failure'));

      final adapter = StyletStylusInputAdapter(
        styletInstance: mockStylet,
      );

      final sample = adapter.fromPointerEvent(event);

      expect(sample.pointerKind, PointerKind.mouse);
      expect(sample.localX, 25);
      expect(adapter.supportsEnhancedTelemetry, isFalse);
    });
  });
}
