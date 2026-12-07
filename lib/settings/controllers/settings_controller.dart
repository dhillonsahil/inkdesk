import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/settings/models/app_settings.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';

/// Immutable state exposed by [SettingsController].
final class SettingsState {
  /// Creates [SettingsState].
  const SettingsState({
    this.settings = const AppSettings(),
    this.isLoaded = false,
    this.lastError,
  });

  /// Active settings values.
  final AppSettings settings;

  /// True once initial load from [SettingsRepository] has finished.
  final bool isLoaded;

  /// Recoverable error from the most recent load/save operation, if any.
  final AppError? lastError;

  /// Returns a copy with updated fields.
  SettingsState copyWith({
    AppSettings? settings,
    bool? isLoaded,
    AppError? lastError,
    bool clearError = false,
  }) {
    return SettingsState(
      settings: settings ?? this.settings,
      isLoaded: isLoaded ?? this.isLoaded,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Manages [AppSettings] lifecycle and persists changes locally.
final class SettingsController extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    unawaited(Future<void>.microtask(_load));
    return const SettingsState();
  }

  SettingsRepository get _repository => ref.read(settingsRepositoryProvider);

  Future<void> _load() async {
    final result = await _repository.loadSettings();
    result.fold(
      onSuccess: (loaded) {
        state = state.copyWith(
          settings: loaded,
          isLoaded: true,
          clearError: true,
        );
      },
      onFailure: (error, _) {
        state = state.copyWith(
          isLoaded: true,
          lastError: error is AppError
              ? error
              : UnexpectedError(
                  message: 'Could not load settings.',
                  recoverySuggestion: 'Using default settings.',
                  cause: error,
                ),
        );
      },
    );
  }

  /// Updates [AppSettings] in memory immediately and persists asynchronously.
  Future<void> updateSettings(AppSettings next) async {
    state = state.copyWith(settings: next, clearError: true);
    final result = await _repository.saveSettings(next);
    result.fold(
      onSuccess: (_) {},
      onFailure: (error, _) {
        state = state.copyWith(
          lastError: error is AppError
              ? error
              : UnexpectedError(
                  message: 'Failed to persist settings.',
                  recoverySuggestion: 'Check local storage permissions.',
                  cause: error,
                ),
        );
      },
    );
  }

  /// Updates theme preference.
  Future<void> setThemePreference(AppThemePreference preference) =>
      updateSettings(state.settings.copyWith(themePreference: preference));

  /// Cycles between Light, Dark, and System themes.
  Future<void> toggleDarkMode() {
    final next = state.settings.themePreference == AppThemePreference.dark
        ? AppThemePreference.light
        : AppThemePreference.dark;
    return setThemePreference(next);
  }

  /// Updates UI scale factor clamped to `[0.8, 1.5]`.
  Future<void> setUiScale(double scale) => updateSettings(
        state.settings.copyWith(uiScale: scale.clamp(0.8, 1.5)),
      );

  /// Updates active pointer input policy.
  Future<void> setInputPolicy(InputPolicy policy) =>
      updateSettings(state.settings.copyWith(inputPolicy: policy));

  /// Cycles through available input policies.
  Future<void> cycleInputPolicy() {
    const values = InputPolicy.values;
    final nextIndex =
        (values.indexOf(state.settings.inputPolicy) + 1) % values.length;
    return setInputPolicy(values[nextIndex]);
  }

  /// Toggles palm rejection.
  Future<void> setPalmRejection({required bool enabled}) =>
      updateSettings(state.settings.copyWith(palmRejectionEnabled: enabled));

  /// Updates autosave interval in seconds.
  Future<void> setAutosaveIntervalSeconds(int seconds) => updateSettings(
        state.settings.copyWith(autosaveIntervalSeconds: seconds.clamp(10, 600)),
      );

  /// Updates performance overlay visibility.
  Future<void> setPerformanceOverlay({required bool enabled}) =>
      updateSettings(state.settings.copyWith(showPerformanceOverlay: enabled));

  /// Resets all preferences back to factory defaults.
  Future<void> resetToDefaults() async {
    final result = await _repository.resetSettings();
    result.fold(
      onSuccess: (defaults) {
        state = state.copyWith(settings: defaults, clearError: true);
      },
      onFailure: (error, _) {
        state = state.copyWith(
          lastError: error is AppError
              ? error
              : UnexpectedError(
                  message: 'Failed to reset settings.',
                  recoverySuggestion: 'Restart InkDesk and try again.',
                  cause: error,
                ),
        );
      },
    );
  }
}

/// Riverpod provider for [SettingsController].
final settingsControllerProvider =
    NotifierProvider<SettingsController, SettingsState>(SettingsController.new);
