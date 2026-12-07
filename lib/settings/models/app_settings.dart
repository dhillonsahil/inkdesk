import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:material_ui/material_ui.dart';

/// Theme preference for the workspace chrome (never alters document page colors).
enum AppThemePreference {
  /// Follow the operating system light/dark mode.
  system,

  /// Light workspace UI.
  light,

  /// Dark workspace UI.
  dark,
}

/// Immutable application settings persisted locally.
final class AppSettings {
  /// Creates [AppSettings].
  const AppSettings({
    this.themePreference = AppThemePreference.system,
    this.uiScale = 1.0,
    this.inputPolicy = InputPolicy.penOnly,
    this.palmRejectionEnabled = true,
    this.defaultZoom = AppConstants.defaultZoom,
    this.autosaveIntervalSeconds = AppConstants.defaultAutosaveIntervalSeconds,
    this.pressureBehavior = PressureBehavior.pressureWidth,
    this.smoothingStrength = 0.45,
    this.showPageShadows = true,
    this.showRulers = false,
    this.showGrid = false,
    this.snapToGrid = false,
    this.diagnosticLoggingEnabled = false,
    this.showPerformanceOverlay = false,
    this.defaultSaveDirectory,
    this.defaultExportDirectory,
    this.exportDpi = 150,
  });

  /// Workspace theme mode.
  final AppThemePreference themePreference;

  /// UI scale multiplier (`0.8` to `1.5`) for accessibility and HiDPI monitors.
  final double uiScale;

  /// Active pointer filtering policy.
  final InputPolicy inputPolicy;

  /// Whether capacitive touch is suppressed while a stylus is active.
  final bool palmRejectionEnabled;

  /// Default canvas zoom factor.
  final double defaultZoom;

  /// Autosave interval in seconds.
  final int autosaveIntervalSeconds;

  /// Default pressure mapping behavior.
  final PressureBehavior pressureBehavior;

  /// Default stroke smoothing factor in `[0.0, 1.0]`.
  final double smoothingStrength;

  /// Whether subtle page elevation shadows are drawn on the canvas.
  final bool showPageShadows;

  /// Whether page rulers are shown.
  final bool showRulers;

  /// Whether alignment grid is shown on the canvas.
  final bool showGrid;

  /// Whether selection/shape dragging snaps to grid/page edges.
  final bool snapToGrid;

  /// Enables local diagnostic logging in release builds when opted in.
  final bool diagnosticLoggingEnabled;

  /// Displays debug FPS/input-rate HUD when true.
  final bool showPerformanceOverlay;

  /// Optional custom default folder for `.inkdesk` projects.
  final String? defaultSaveDirectory;

  /// Optional custom default folder for exported PDFs/images.
  final String? defaultExportDirectory;

  /// Default raster DPI for exports.
  final int exportDpi;

  /// Resolves [themePreference] into Flutter's [ThemeMode].
  ThemeMode get flutterThemeMode => switch (themePreference) {
        AppThemePreference.system => ThemeMode.system,
        AppThemePreference.light => ThemeMode.light,
        AppThemePreference.dark => ThemeMode.dark,
      };

  /// Returns a copy with overridden properties.
  AppSettings copyWith({
    AppThemePreference? themePreference,
    double? uiScale,
    InputPolicy? inputPolicy,
    bool? palmRejectionEnabled,
    double? defaultZoom,
    int? autosaveIntervalSeconds,
    PressureBehavior? pressureBehavior,
    double? smoothingStrength,
    bool? showPageShadows,
    bool? showRulers,
    bool? showGrid,
    bool? snapToGrid,
    bool? diagnosticLoggingEnabled,
    bool? showPerformanceOverlay,
    String? defaultSaveDirectory,
    String? defaultExportDirectory,
    int? exportDpi,
  }) {
    return AppSettings(
      themePreference: themePreference ?? this.themePreference,
      uiScale: uiScale ?? this.uiScale,
      inputPolicy: inputPolicy ?? this.inputPolicy,
      palmRejectionEnabled: palmRejectionEnabled ?? this.palmRejectionEnabled,
      defaultZoom: defaultZoom ?? this.defaultZoom,
      autosaveIntervalSeconds:
          autosaveIntervalSeconds ?? this.autosaveIntervalSeconds,
      pressureBehavior: pressureBehavior ?? this.pressureBehavior,
      smoothingStrength: smoothingStrength ?? this.smoothingStrength,
      showPageShadows: showPageShadows ?? this.showPageShadows,
      showRulers: showRulers ?? this.showRulers,
      showGrid: showGrid ?? this.showGrid,
      snapToGrid: snapToGrid ?? this.snapToGrid,
      diagnosticLoggingEnabled:
          diagnosticLoggingEnabled ?? this.diagnosticLoggingEnabled,
      showPerformanceOverlay:
          showPerformanceOverlay ?? this.showPerformanceOverlay,
      defaultSaveDirectory: defaultSaveDirectory ?? this.defaultSaveDirectory,
      defaultExportDirectory:
          defaultExportDirectory ?? this.defaultExportDirectory,
      exportDpi: exportDpi ?? this.exportDpi,
    );
  }
}
