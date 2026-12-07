import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/ink/models/ink_models.dart';

/// Eraser behavior modes supported in Milestone 3.
enum EraserMode {
  /// Removes entire strokes/objects intersected by the eraser tip.
  stroke,

  /// Precision area eraser using configurable [InkToolSettingsState.eraserRadius].
  area,
}

/// Named pen preset for quick switching in the Properties inspector.
@immutable
final class PenPreset {
  /// Creates a [PenPreset].
  const PenPreset({
    required this.name,
    required this.config,
  });

  /// Display name.
  final String name;

  /// Brush configuration.
  final InkToolConfig config;
}

/// Immutable brush, highlighter, eraser, and swatch configuration state.
@immutable
final class InkToolSettingsState {
  /// Creates an [InkToolSettingsState].
  const InkToolSettingsState({
    this.penConfig = const InkToolConfig(),
    this.highlighterConfig = const InkToolConfig(
      colorValue: 0xFFFACC15,
      baseWidth: 16,
      minWidth: 12,
      maxWidth: 28,
      opacity: 0.42,
      pressureBehavior: PressureBehavior.fixedWidth,
      smoothingStrength: 0.35,
    ),
    this.eraserMode = EraserMode.stroke,
    this.eraserRadius = 12,
    this.recentColors = const <int>[
      0xFF1E293B, // Slate Black
      0xFF2563EB, // Royal Blue
      0xFFDC2626, // Crimson Red
      0xFF16A34A, // Forest Green
      0xFF9333EA, // Violet
      0xFFD97706, // Amber
      0xFF0891B2, // Cyan
      0xFFFFFFFF, // White (for dark paper)
    ],
  });

  /// Active pen tool configuration.
  final InkToolConfig penConfig;

  /// Active highlighter tool configuration.
  final InkToolConfig highlighterConfig;

  /// Active eraser mode.
  final EraserMode eraserMode;

  /// Eraser tip radius in page points (`4` to `48`).
  final double eraserRadius;

  /// Most recently selected ARGB colors.
  final List<int> recentColors;

  /// Default built-in pen presets.
  static const List<PenPreset> builtInPresets = <PenPreset>[
    PenPreset(
      name: 'Fine Note',
      config: InkToolConfig(
        baseWidth: 1.8,
        minWidth: 0.7,
        maxWidth: 3.4,
      ),
    ),
    PenPreset(
      name: 'Medium Fountain',
      config: InkToolConfig(
        baseWidth: 2.8,
        minWidth: 1,
        maxWidth: 6.2,
      ),
    ),
    PenPreset(
      name: 'Bold Marker',
      config: InkToolConfig(
        baseWidth: 4.8,
        minWidth: 2.2,
        maxWidth: 9.5,
      ),
    ),
    PenPreset(
      name: 'Technical Fixed',
      config: InkToolConfig(
        baseWidth: 2,
        minWidth: 2,
        maxWidth: 2,
        pressureBehavior: PressureBehavior.fixedWidth,
        smoothingStrength: 0.25,
      ),
    ),
  ];

  /// Built-in highlighter color swatches.
  static const List<int> highlighterSwatches = <int>[
    0xFFFACC15, // Yellow
    0xFF4ADE80, // Green
    0xFFF472B6, // Pink
    0xFF38BDF8, // Cyan
    0xFFFB923C, // Orange
  ];

  /// Returns a copy with overridden properties.
  InkToolSettingsState copyWith({
    InkToolConfig? penConfig,
    InkToolConfig? highlighterConfig,
    EraserMode? eraserMode,
    double? eraserRadius,
    List<int>? recentColors,
  }) {
    return InkToolSettingsState(
      penConfig: penConfig ?? this.penConfig,
      highlighterConfig: highlighterConfig ?? this.highlighterConfig,
      eraserMode: eraserMode ?? this.eraserMode,
      eraserRadius: eraserRadius ?? this.eraserRadius,
      recentColors: recentColors ?? this.recentColors,
    );
  }
}

/// Manages pen, highlighter, and eraser tool parameters.
final class InkToolSettingsController extends Notifier<InkToolSettingsState> {
  @override
  InkToolSettingsState build() => const InkToolSettingsState();

  /// Updates the active pen color and tracks it in [InkToolSettingsState.recentColors].
  void setPenColor(int argb) {
    final nextRecent = <int>[
      argb,
      ...state.recentColors.where((c) => c != argb),
    ].take(8).toList();
    state = state.copyWith(
      penConfig: state.penConfig.copyWith(colorValue: argb),
      recentColors: nextRecent,
    );
  }

  /// Updates pen base width and scales min/max proportionally.
  void setPenWidth(double baseWidth) {
    final clamped = baseWidth.clamp(0.5, 24.0);
    state = state.copyWith(
      penConfig: state.penConfig.copyWith(
        baseWidth: clamped,
        minWidth: (clamped * 0.35).clamp(0.3, 18.0),
        maxWidth: (clamped * 2.1).clamp(0.8, 36.0),
      ),
    );
  }

  /// Updates pen opacity (`0.1` to `1.0`).
  void setPenOpacity(double opacity) {
    state = state.copyWith(
      penConfig: state.penConfig.copyWith(opacity: opacity.clamp(0.1, 1.0)),
    );
  }

  /// Updates pen pressure mapping mode.
  void setPenPressureBehavior(PressureBehavior behavior) {
    state = state.copyWith(
      penConfig: state.penConfig.copyWith(pressureBehavior: behavior),
    );
  }

  /// Updates pen smoothing strength (`0.0` to `1.0`).
  void setPenSmoothing(double strength) {
    state = state.copyWith(
      penConfig: state.penConfig.copyWith(
        smoothingStrength: strength.clamp(0.0, 1.0),
      ),
    );
  }

  /// Updates pen pressure curve gamma (`0.4` to `2.5`).
  void setPenPressureGamma(double gamma) {
    state = state.copyWith(
      penConfig: state.penConfig.copyWith(
        pressureGamma: gamma.clamp(0.4, 2.5),
      ),
    );
  }

  /// Toggles straight-line drawing for the pen.
  void setPenStraightLineMode({required bool enabled}) {
    state = state.copyWith(
      penConfig: state.penConfig.copyWith(straightLineMode: enabled),
    );
  }

  /// Applies a built-in [PenPreset] while retaining current pen color.
  void applyPenPreset(PenPreset preset) {
    state = state.copyWith(
      penConfig: preset.config.copyWith(
        colorValue: state.penConfig.colorValue,
      ),
    );
  }

  /// Updates highlighter color.
  void setHighlighterColor(int argb) {
    state = state.copyWith(
      highlighterConfig: state.highlighterConfig.copyWith(colorValue: argb),
    );
  }

  /// Updates highlighter width (`4` to `48`).
  void setHighlighterWidth(double width) {
    state = state.copyWith(
      highlighterConfig: state.highlighterConfig.copyWith(
        baseWidth: width.clamp(4.0, 48.0),
      ),
    );
  }

  /// Updates highlighter opacity (`0.15` to `0.8`).
  void setHighlighterOpacity(double opacity) {
    state = state.copyWith(
      highlighterConfig: state.highlighterConfig.copyWith(
        opacity: opacity.clamp(0.15, 0.8),
      ),
    );
  }

  /// Toggles straight-line mode for the highlighter.
  void setHighlighterStraightLineMode({required bool enabled}) {
    state = state.copyWith(
      highlighterConfig: state.highlighterConfig.copyWith(
        straightLineMode: enabled,
      ),
    );
  }

  /// Switches between stroke and area eraser modes.
  void setEraserMode(EraserMode mode) {
    state = state.copyWith(eraserMode: mode);
  }

  /// Sets eraser radius in page points (`4` to `48`).
  void setEraserRadius(double radius) {
    state = state.copyWith(eraserRadius: radius.clamp(4.0, 48.0));
  }
}

/// Riverpod provider for [InkToolSettingsController].
final inkToolSettingsControllerProvider =
    NotifierProvider<InkToolSettingsController, InkToolSettingsState>(
  InkToolSettingsController.new,
);
