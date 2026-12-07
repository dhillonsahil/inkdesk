import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/settings/shortcut_registry.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:path/path.dart' as p;

/// Action triggered while holding a stylus barrel/side button (when exposed by
/// the OS pointer stack).
enum PenButtonAction {
  /// Ignore direct barrel button bitmask (rely on Wacom app-specific keys).
  none('None (Use Wacom Mapping)'),

  /// Hold barrel button to temporarily switch to Eraser, release to return.
  temporaryEraser('Hold for Temporary Eraser'),

  /// Hold barrel button to temporarily pan canvas, release to return.
  temporaryPan('Hold for Temporary Pan');

  const PenButtonAction(this.label);

  /// Human-readable label.
  final String label;
}

/// Immutable state exposed by [ShortcutController].
@immutable
final class ShortcutState {
  /// Creates a [ShortcutState].
  const ShortcutState({
    required this.bindings,
    this.primaryBarrelAction = PenButtonAction.temporaryEraser,
    this.secondaryBarrelAction = PenButtonAction.temporaryPan,
    this.revision = 0,
  });

  /// Active command-to-shortcut map.
  final Map<AppCommandId, ShortcutBinding> bindings;

  /// Action while holding stylus primary barrel button.
  final PenButtonAction primaryBarrelAction;

  /// Action while holding stylus secondary barrel button.
  final PenButtonAction secondaryBarrelAction;

  /// Monotonic counter incremented on updates so UI rebuilds cleanly.
  final int revision;

  /// Converts a [ShortcutBinding] into a Flutter [SingleActivator].
  static SingleActivator toActivator(
    ShortcutBinding binding, {
    required bool isMacOs,
  }) {
    final key =
        LogicalKeyboardKey.findKeyByKeyId(binding.keyId) ??
        LogicalKeyboardKey(binding.keyId);
    return SingleActivator(
      key,
      control: binding.primaryModifier && !isMacOs,
      meta: binding.primaryModifier && isMacOs,
      shift: binding.shift,
      alt: binding.alt,
    );
  }

  /// Returns a copy with overridden properties.
  ShortcutState copyWith({
    Map<AppCommandId, ShortcutBinding>? bindings,
    PenButtonAction? primaryBarrelAction,
    PenButtonAction? secondaryBarrelAction,
    int? revision,
  }) {
    return ShortcutState(
      bindings: bindings ?? this.bindings,
      primaryBarrelAction: primaryBarrelAction ?? this.primaryBarrelAction,
      secondaryBarrelAction:
          secondaryBarrelAction ?? this.secondaryBarrelAction,
      revision: revision ?? this.revision,
    );
  }
}

/// Manages customizable application-scoped keyboard shortcuts, conflict checks,
/// JSON profile import/export, and temporary stylus barrel-button behaviors.
final class ShortcutController extends Notifier<ShortcutState> {
  static const _profileFileName = 'shortcut_profile.json';

  @override
  ShortcutState build() {
    final registry = ref.read(commandRegistryProvider);
    unawaited(Future<void>.microtask(_loadSavedProfile));
    return ShortcutState(bindings: registry.bindings);
  }

  CommandRegistry get _registry => ref.read(commandRegistryProvider);
  FileSystemService get _fs => ref.read(fileSystemServiceProvider);

  Future<void> _loadSavedProfile() async {
    final supportDir = await _fs.getAppSupportDirectory();
    if (supportDir case Success<String>(:final value)) {
      final path = p.join(value, _profileFileName);
      if (await _fs.fileExists(path)) {
        final raw = await _fs.readString(path);
        if (raw case Success<String>(value: final jsonStr)) {
          try {
            _registry.importProfileJson(jsonStr);
            state = state.copyWith(
              bindings: _registry.bindings,
              revision: state.revision + 1,
            );
          } on FormatException {
            // Keep defaults safely if saved profile was malformed.
          }
        }
      }
    }
  }

  Future<void> _persistProfile() async {
    final supportDir = await _fs.getAppSupportDirectory();
    if (supportDir case Success<String>(:final value)) {
      await _fs.writeStringAtomically(
        p.join(value, _profileFileName),
        _registry.exportProfileJson(),
      );
    }
  }

  /// Returns conflicting commands for [candidate] without committing yet.
  List<AppCommandId> previewConflicts(
    ShortcutBinding candidate, {
    required AppCommandId forCommand,
  }) {
    return _registry.findConflicts(candidate, excluding: forCommand);
  }

  /// Updates the shortcut binding for [command] and persists locally.
  Future<List<AppCommandId>> setShortcut(
    AppCommandId command,
    ShortcutBinding binding,
  ) async {
    final conflicts = _registry.setBinding(command, binding);
    state = state.copyWith(
      bindings: _registry.bindings,
      revision: state.revision + 1,
    );
    await _persistProfile();
    return conflicts;
  }

  /// Resets all shortcuts to platform defaults and persists locally.
  Future<void> resetToDefaults() async {
    _registry.resetToDefaults();
    state = state.copyWith(
      bindings: _registry.bindings,
      revision: state.revision + 1,
    );
    await _persistProfile();
  }

  /// Exports active shortcuts as formatted JSON.
  String exportProfileJson() => _registry.exportProfileJson();

  /// Imports shortcuts from JSON and persists locally.
  Future<Result<void>> importProfileJson(String rawJson) async {
    try {
      _registry.importProfileJson(rawJson);
      state = state.copyWith(
        bindings: _registry.bindings,
        revision: state.revision + 1,
      );
      await _persistProfile();
      return const Success<void>(null);
    } on FormatException catch (e) {
      return Failure<void>(e);
    }
  }

  /// Sets the temporary tool mode for stylus barrel button 1.
  void setPrimaryBarrelAction(PenButtonAction action) {
    state = state.copyWith(primaryBarrelAction: action);
  }

  /// Sets the temporary tool mode for stylus barrel button 2.
  void setSecondaryBarrelAction(PenButtonAction action) {
    state = state.copyWith(secondaryBarrelAction: action);
  }
}

/// Riverpod provider for [ShortcutController].
final shortcutControllerProvider =
    NotifierProvider<ShortcutController, ShortcutState>(
  ShortcutController.new,
);
