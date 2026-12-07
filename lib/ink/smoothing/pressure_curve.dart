import 'dart:math' as math;

import 'package:inkdesk/ink/models/ink_models.dart';

/// Maps normalized stylus pressure `[0.0, 1.0]` to effective stroke width and
/// opacity according to [InkToolConfig].
abstract final class PressureCurve {
  /// Applies [gamma] to [pressure] clamped within `[0.0, 1.0]`.
  static double applyGamma(double pressure, double gamma) {
    final p = pressure.clamp(0.0, 1.0);
    if (gamma <= 0 || (gamma - 1.0).abs() < 1e-4) {
      return p;
    }
    return math.pow(p, gamma).toDouble().clamp(0.0, 1.0);
  }

  /// Computes effective stroke width in page points for a given [point].
  static double widthForPoint(
    InkPoint point,
    InkToolConfig config,
  ) {
    if (config.pressureBehavior == PressureBehavior.fixedWidth ||
        config.pressureBehavior == PressureBehavior.pressureOpacity) {
      return config.baseWidth;
    }

    // Fallback cleanly when non-stylus devices report neutral/no pressure.
    final isStylus =
        point.pointerKind == PointerKind.stylus ||
        point.pointerKind == PointerKind.eraserTip;
    if (!isStylus && (point.pressure - 0.5).abs() < 1e-4) {
      return config.baseWidth;
    }

    final curved = applyGamma(point.pressure, config.pressureGamma);
    final minW = math.min(config.minWidth, config.maxWidth);
    final maxW = math.max(config.minWidth, config.maxWidth);
    return minW + (maxW - minW) * curved;
  }

  /// Computes effective stroke opacity in `[0.05, 1.0]` for a given [point].
  static double opacityForPoint(
    InkPoint point,
    InkToolConfig config,
  ) {
    if (config.pressureBehavior != PressureBehavior.pressureOpacity &&
        config.pressureBehavior != PressureBehavior.pressureWidthAndOpacity) {
      return config.opacity.clamp(0.0, 1.0);
    }

    final isStylus =
        point.pointerKind == PointerKind.stylus ||
        point.pointerKind == PointerKind.eraserTip;
    if (!isStylus && (point.pressure - 0.5).abs() < 1e-4) {
      return config.opacity.clamp(0.0, 1.0);
    }

    final curved = applyGamma(point.pressure, config.pressureGamma);
    final modulated = config.opacity * (0.25 + 0.75 * curved);
    return modulated.clamp(0.05, 1.0);
  }
}
