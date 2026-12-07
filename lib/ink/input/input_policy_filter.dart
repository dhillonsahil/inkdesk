import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/ink/models/ink_models.dart';

/// Decision returned by [InputPolicyFilter] for an incoming pointer sample.
enum PointerAcceptance {
  /// Pointer should draw/erase with the active ink/annotation tool.
  allowDrawing,

  /// Pointer should pan/zoom the viewport instead of creating strokes.
  allowPanZoomOnly,

  /// Pointer should be ignored (e.g. palm rejection or pen-only policy).
  ignore,
}

/// Stateful palm-rejection and [InputPolicy] evaluator.
///
/// Tracks whether a stylus is hovering or actively contacting the digitizer
/// (plus a brief [stylusCooldownMicros] guard after pen lift) so accidental palm
/// touches never create stray ink marks.
final class InputPolicyFilter {
  /// Creates an [InputPolicyFilter].
  InputPolicyFilter({
    this.stylusCooldownMicros = 450000,
  });

  /// Microseconds after the last stylus hover/up event during which palm
  /// touches are still suppressed (defaults to 450 ms).
  final int stylusCooldownMicros;

  bool _isStylusDownOrHovering = false;
  int _lastStylusTimestampMicros = -1;

  /// Whether a stylus is currently active or within the palm-rejection cooldown.
  bool isStylusRecentlyActive(int timestampMicros) {
    if (_isStylusDownOrHovering) {
      return true;
    }
    if (_lastStylusTimestampMicros < 0) {
      return false;
    }
    return (timestampMicros - _lastStylusTimestampMicros) <=
        stylusCooldownMicros;
  }

  /// Evaluates [sample] against [policy] and [palmRejectionEnabled].
  PointerAcceptance evaluate(
    StylusInputSample sample, {
    required InputPolicy policy,
    required bool palmRejectionEnabled,
  }) {
    final isStylus =
        sample.pointerKind == PointerKind.stylus ||
        sample.pointerKind == PointerKind.eraserTip;

    if (isStylus) {
      _lastStylusTimestampMicros = sample.timestampMicros;
      _isStylusDownOrHovering =
          sample.phase == StylusSamplePhase.down ||
          sample.phase == StylusSamplePhase.move ||
          sample.phase == StylusSamplePhase.hover;
      return PointerAcceptance.allowDrawing;
    }

    final isMouseLike =
        sample.pointerKind == PointerKind.mouse ||
        sample.pointerKind == PointerKind.trackpad;

    if (isMouseLike) {
      return switch (policy) {
        InputPolicy.penOnly => PointerAcceptance.ignore,
        InputPolicy.penAndMouse ||
        InputPolicy.penMouseAndTouch ||
        InputPolicy.touchDrawingEnabled ||
        InputPolicy.touchPanZoomOnly =>
          PointerAcceptance.allowDrawing,
      };
    }

    if (sample.pointerKind == PointerKind.touch) {
      if (policy == InputPolicy.touchPanZoomOnly) {
        return PointerAcceptance.allowPanZoomOnly;
      }

      if (palmRejectionEnabled &&
          policy != InputPolicy.touchDrawingEnabled &&
          isStylusRecentlyActive(sample.timestampMicros)) {
        return PointerAcceptance.ignore;
      }

      return switch (policy) {
        InputPolicy.penOnly => PointerAcceptance.ignore,
        InputPolicy.penAndMouse => PointerAcceptance.ignore,
        InputPolicy.penMouseAndTouch ||
        InputPolicy.touchDrawingEnabled =>
          PointerAcceptance.allowDrawing,
        InputPolicy.touchPanZoomOnly => PointerAcceptance.allowPanZoomOnly,
      };
    }

    return policy == InputPolicy.penOnly
        ? PointerAcceptance.ignore
        : PointerAcceptance.allowDrawing;
  }

  /// Resets tracked stylus activity state.
  void reset() {
    _isStylusDownOrHovering = false;
    _lastStylusTimestampMicros = -1;
  }
}
