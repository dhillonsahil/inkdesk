import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/settings/models/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistence contract for lightweight application preferences.
abstract interface class SettingsRepository {
  /// Loads persisted [AppSettings], returning defaults if unset.
  Future<Result<AppSettings>> loadSettings();

  /// Persists [settings] locally.
  Future<Result<void>> saveSettings(AppSettings settings);

  /// Resets all preferences back to factory defaults.
  Future<Result<AppSettings>> resetSettings();
}

/// Lightweight preferences persistence backed by `shared_preferences`.
final class SharedPreferencesSettingsRepository implements SettingsRepository {
  /// Creates a [SharedPreferencesSettingsRepository].
  const SharedPreferencesSettingsRepository();

  static const _kTheme = 'inkdesk.theme';
  static const _kUiScale = 'inkdesk.uiScale';
  static const _kInputPolicy = 'inkdesk.inputPolicy';
  static const _kPalmRejection = 'inkdesk.palmRejection';
  static const _kDefaultZoom = 'inkdesk.defaultZoom';
  static const _kAutosaveSeconds = 'inkdesk.autosaveSeconds';
  static const _kShowPageShadows = 'inkdesk.showPageShadows';
  static const _kShowRulers = 'inkdesk.showRulers';
  static const _kShowGrid = 'inkdesk.showGrid';
  static const _kSnapToGrid = 'inkdesk.snapToGrid';
  static const _kDiagnosticLogging = 'inkdesk.diagnosticLogging';
  static const _kShowPerfOverlay = 'inkdesk.showPerfOverlay';
  static const _kDefaultSaveDir = 'inkdesk.defaultSaveDir';
  static const _kDefaultExportDir = 'inkdesk.defaultExportDir';
  static const _kExportDpi = 'inkdesk.exportDpi';

  @override
  Future<Result<AppSettings>> loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      const defaults = AppSettings();

      final themeName = prefs.getString(_kTheme);
      final theme = AppThemePreference.values.firstWhere(
        (e) => e.name == themeName,
        orElse: () => defaults.themePreference,
      );

      final policyName = prefs.getString(_kInputPolicy);
      final inputPolicy = InputPolicy.values.firstWhere(
        (e) => e.name == policyName,
        orElse: () => defaults.inputPolicy,
      );

      return Success<AppSettings>(
        AppSettings(
          themePreference: theme,
          uiScale: prefs.getDouble(_kUiScale) ?? defaults.uiScale,
          inputPolicy: inputPolicy,
          palmRejectionEnabled:
              prefs.getBool(_kPalmRejection) ?? defaults.palmRejectionEnabled,
          defaultZoom: prefs.getDouble(_kDefaultZoom) ?? defaults.defaultZoom,
          autosaveIntervalSeconds: prefs.getInt(_kAutosaveSeconds) ??
              defaults.autosaveIntervalSeconds,
          showPageShadows:
              prefs.getBool(_kShowPageShadows) ?? defaults.showPageShadows,
          showRulers: prefs.getBool(_kShowRulers) ?? defaults.showRulers,
          showGrid: prefs.getBool(_kShowGrid) ?? defaults.showGrid,
          snapToGrid: prefs.getBool(_kSnapToGrid) ?? defaults.snapToGrid,
          diagnosticLoggingEnabled: prefs.getBool(_kDiagnosticLogging) ??
              defaults.diagnosticLoggingEnabled,
          showPerformanceOverlay: prefs.getBool(_kShowPerfOverlay) ??
              defaults.showPerformanceOverlay,
          defaultSaveDirectory: prefs.getString(_kDefaultSaveDir),
          defaultExportDirectory: prefs.getString(_kDefaultExportDir),
          exportDpi: prefs.getInt(_kExportDpi) ?? defaults.exportDpi,
        ),
      );
    } on Exception catch (e, st) {
      return Failure<AppSettings>(
        FileSystemError(
          message: 'Could not read saved preferences; using defaults.',
          recoverySuggestion: 'Check local application preferences storage.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<Result<void>> saveSettings(AppSettings settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kTheme, settings.themePreference.name);
      await prefs.setDouble(_kUiScale, settings.uiScale);
      await prefs.setString(_kInputPolicy, settings.inputPolicy.name);
      await prefs.setBool(_kPalmRejection, settings.palmRejectionEnabled);
      await prefs.setDouble(_kDefaultZoom, settings.defaultZoom);
      await prefs.setInt(_kAutosaveSeconds, settings.autosaveIntervalSeconds);
      await prefs.setBool(_kShowPageShadows, settings.showPageShadows);
      await prefs.setBool(_kShowRulers, settings.showRulers);
      await prefs.setBool(_kShowGrid, settings.showGrid);
      await prefs.setBool(_kSnapToGrid, settings.snapToGrid);
      await prefs.setBool(
        _kDiagnosticLogging,
        settings.diagnosticLoggingEnabled,
      );
      await prefs.setBool(_kShowPerfOverlay, settings.showPerformanceOverlay);
      if (settings.defaultSaveDirectory != null) {
        await prefs.setString(_kDefaultSaveDir, settings.defaultSaveDirectory!);
      }
      if (settings.defaultExportDirectory != null) {
        await prefs.setString(
          _kDefaultExportDir,
          settings.defaultExportDirectory!,
        );
      }
      await prefs.setInt(_kExportDpi, settings.exportDpi);
      return const Success<void>(null);
    } on Exception catch (e, st) {
      return Failure<void>(
        FileSystemError(
          message: 'Failed to save preferences.',
          recoverySuggestion: 'Retry or verify local storage permissions.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<Result<AppSettings>> resetSettings() async {
    const defaults = AppSettings();
    final saved = await saveSettings(defaults);
    return saved.map((_) => defaults);
  }
}

/// In-memory [SettingsRepository] useful for deterministic unit and widget tests.
final class InMemorySettingsRepository implements SettingsRepository {
  /// Creates an [InMemorySettingsRepository].
  InMemorySettingsRepository([this._current = const AppSettings()]);

  AppSettings _current;

  @override
  Future<Result<AppSettings>> loadSettings() async =>
      Success<AppSettings>(_current);

  @override
  Future<Result<void>> saveSettings(AppSettings settings) async {
    _current = settings;
    return const Success<void>(null);
  }

  @override
  Future<Result<AppSettings>> resetSettings() async {
    _current = const AppSettings();
    return Success<AppSettings>(_current);
  }
}
