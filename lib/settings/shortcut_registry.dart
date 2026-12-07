import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Canonical application-scoped command identifiers.
///
/// Every tool, navigation, document, and workspace action is registered here so
/// keyboard shortcuts and Wacom application-specific pen button mappings stay
/// consistent and conflict-checked.
enum AppCommandId {
  /// Activate Pen tool.
  activatePen('tool.pen', 'Activate Pen', 'Tools'),

  /// Activate Highlighter tool.
  activateHighlighter('tool.highlighter', 'Activate Highlighter', 'Tools'),

  /// Activate Eraser tool.
  activateEraser('tool.eraser', 'Activate Eraser', 'Tools'),

  /// Activate Select / Lasso tool.
  activateSelect('tool.select', 'Activate Select / Lasso', 'Tools'),

  /// Activate Pan / Navigate tool.
  activatePan('tool.pan', 'Activate Pan', 'Tools'),

  /// Activate Text box tool.
  activateText('tool.text', 'Activate Text', 'Tools'),

  /// Undo last command.
  undo('edit.undo', 'Undo', 'Edit'),

  /// Redo last undone command.
  redo('edit.redo', 'Redo', 'Edit'),

  /// Delete selected annotations.
  deleteSelection('edit.delete', 'Delete Selection', 'Edit'),

  /// Duplicate selected annotations.
  duplicateSelection('edit.duplicate', 'Duplicate Selection', 'Edit'),

  /// Copy selected annotations.
  copy('edit.copy', 'Copy', 'Edit'),

  /// Paste annotations.
  paste('edit.paste', 'Paste', 'Edit'),

  /// Cut selected annotations.
  cut('edit.cut', 'Cut', 'Edit'),

  /// Select all annotations on current page.
  selectAll('edit.selectAll', 'Select All', 'Edit'),

  /// Clear selection.
  deselect('edit.deselect', 'Deselect', 'Edit'),

  /// Zoom in around viewport center or cursor.
  zoomIn('view.zoomIn', 'Zoom In', 'View'),

  /// Zoom out.
  zoomOut('view.zoomOut', 'Zoom Out', 'View'),

  /// Fit active page inside viewport.
  fitPage('view.fitPage', 'Fit Page', 'View'),

  /// Fit active page width inside viewport.
  fitWidth('view.fitWidth', 'Fit Width', 'View'),

  /// Reset zoom to 100%.
  actualSize('view.actualSize', 'Actual Size (100%)', 'View'),

  /// Navigate to next page.
  nextPage('nav.nextPage', 'Next Page', 'Navigation'),

  /// Navigate to previous page.
  previousPage('nav.previousPage', 'Previous Page', 'Navigation'),

  /// Open jump-to-page prompt.
  goToPage('nav.goToPage', 'Go to Page', 'Navigation'),

  /// Save active project.
  save('file.save', 'Save', 'File'),

  /// Save active project to a new location.
  saveAs('file.saveAs', 'Save As', 'File'),

  /// Export flattened annotated PDF or images.
  exportPdf('file.exportPdf', 'Export PDF', 'File'),

  /// Open a local PDF or `.inkdesk` project.
  openFile('file.open', 'Open File', 'File'),

  /// Create a new custom notebook.
  newNotebook('file.newNotebook', 'New Notebook', 'File'),

  /// Toggle distraction-free fullscreen mode.
  toggleFullscreen('workspace.fullscreen', 'Toggle Fullscreen', 'Workspace'),

  /// Toggle left document/page sidebar.
  toggleSidebar('workspace.sidebar', 'Toggle Sidebar', 'Workspace'),

  /// Toggle tool rail / toolbar visibility.
  toggleToolbar('workspace.toolbar', 'Toggle Toolbar', 'Workspace'),

  /// Toggle light/dark workspace theme.
  toggleDarkMode('workspace.darkMode', 'Toggle Dark Mode', 'Workspace'),

  /// Cycle input policy (pen only, pen+mouse, touch).
  toggleInputPolicy('input.togglePolicy', 'Toggle Input Policy', 'Input');

  const AppCommandId(this.id, this.label, this.category);

  /// Stable serialized command identifier.
  final String id;

  /// Human-readable command name.
  final String label;

  /// Grouping category for shortcut editor UI.
  final String category;
}

/// Represents a normalized keyboard shortcut chord.
@immutable
final class ShortcutBinding {
  /// Creates a [ShortcutBinding].
  const ShortcutBinding({
    required this.keyId,
    this.primaryModifier = false,
    this.shift = false,
    this.alt = false,
  });

  /// Reconstructs a [ShortcutBinding] from serialized JSON.
  factory ShortcutBinding.fromJson(Map<String, Object?> json) {
    final rawKeyId = json['keyId'];
    if (rawKeyId is! num) {
      throw const FormatException('ShortcutBinding missing numeric "keyId".');
    }
    return ShortcutBinding(
      keyId: rawKeyId.toInt(),
      primaryModifier: json['primaryModifier'] as bool? ?? false,
      shift: json['shift'] as bool? ?? false,
      alt: json['alt'] as bool? ?? false,
    );
  }

  /// Logical key ID from [LogicalKeyboardKey.keyId].
  final int keyId;

  /// Control on Windows/Linux, Command on macOS.
  final bool primaryModifier;

  /// Shift modifier.
  final bool shift;

  /// Alt/Option modifier.
  final bool alt;

  /// Serializes this binding for profile export.
  Map<String, Object?> toJson() => <String, Object?>{
        'keyId': keyId,
        'primaryModifier': primaryModifier,
        'shift': shift,
        'alt': alt,
      };

  /// Produces a human-readable display string such as `Ctrl+Shift+Z` or `Cmd+S`.
  String formatLabel({required bool isMacOs}) {
    final parts = <String>[];
    if (primaryModifier) {
      parts.add(isMacOs ? 'Cmd' : 'Ctrl');
    }
    if (shift) {
      parts.add('Shift');
    }
    if (alt) {
      parts.add(isMacOs ? 'Option' : 'Alt');
    }
    final key = LogicalKeyboardKey.findKeyByKeyId(keyId);
    final label = key?.keyLabel;
    parts.add(label != null && label.isNotEmpty ? label : 'Key#$keyId');
    return parts.join('+');
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ShortcutBinding &&
            other.keyId == keyId &&
            other.primaryModifier == primaryModifier &&
            other.shift == shift &&
            other.alt == alt;
  }

  @override
  int get hashCode => Object.hash(keyId, primaryModifier, shift, alt);
}

/// Central command and shortcut registry with conflict detection and JSON profile
/// import/export for keyboard and Wacom application-specific button workflows.
final class CommandRegistry {
  /// Creates a [CommandRegistry] populated with default desktop shortcuts.
  CommandRegistry({Map<AppCommandId, ShortcutBinding>? initialBindings})
      : _bindings = Map<AppCommandId, ShortcutBinding>.from(
          initialBindings ?? defaultBindings(),
        );

  final Map<AppCommandId, ShortcutBinding> _bindings;

  /// Unmodifiable view of active shortcut bindings.
  Map<AppCommandId, ShortcutBinding> get bindings =>
      Map<AppCommandId, ShortcutBinding>.unmodifiable(_bindings);

  /// Returns the default cross-platform desktop shortcut map.
  static Map<AppCommandId, ShortcutBinding> defaultBindings() {
    return <AppCommandId, ShortcutBinding>{
      AppCommandId.activatePen:
          ShortcutBinding(keyId: LogicalKeyboardKey.keyP.keyId),
      AppCommandId.activateHighlighter:
          ShortcutBinding(keyId: LogicalKeyboardKey.keyH.keyId),
      AppCommandId.activateEraser:
          ShortcutBinding(keyId: LogicalKeyboardKey.keyE.keyId),
      AppCommandId.activateSelect:
          ShortcutBinding(keyId: LogicalKeyboardKey.keyS.keyId),
      AppCommandId.activatePan:
          ShortcutBinding(keyId: LogicalKeyboardKey.space.keyId),
      AppCommandId.activateText:
          ShortcutBinding(keyId: LogicalKeyboardKey.keyT.keyId),
      AppCommandId.undo: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyZ.keyId,
        primaryModifier: true,
      ),
      AppCommandId.redo: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyZ.keyId,
        primaryModifier: true,
        shift: true,
      ),
      AppCommandId.deleteSelection:
          ShortcutBinding(keyId: LogicalKeyboardKey.delete.keyId),
      AppCommandId.duplicateSelection: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyD.keyId,
        primaryModifier: true,
      ),
      AppCommandId.copy: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyC.keyId,
        primaryModifier: true,
      ),
      AppCommandId.paste: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyV.keyId,
        primaryModifier: true,
      ),
      AppCommandId.cut: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyX.keyId,
        primaryModifier: true,
      ),
      AppCommandId.selectAll: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyA.keyId,
        primaryModifier: true,
      ),
      AppCommandId.deselect:
          ShortcutBinding(keyId: LogicalKeyboardKey.escape.keyId),
      AppCommandId.zoomIn: ShortcutBinding(
        keyId: LogicalKeyboardKey.equal.keyId,
        primaryModifier: true,
      ),
      AppCommandId.zoomOut: ShortcutBinding(
        keyId: LogicalKeyboardKey.minus.keyId,
        primaryModifier: true,
      ),
      AppCommandId.fitPage: ShortcutBinding(
        keyId: LogicalKeyboardKey.digit0.keyId,
        primaryModifier: true,
      ),
      AppCommandId.fitWidth: ShortcutBinding(
        keyId: LogicalKeyboardKey.digit1.keyId,
        primaryModifier: true,
      ),
      AppCommandId.actualSize: ShortcutBinding(
        keyId: LogicalKeyboardKey.digit2.keyId,
        primaryModifier: true,
      ),
      AppCommandId.nextPage:
          ShortcutBinding(keyId: LogicalKeyboardKey.pageDown.keyId),
      AppCommandId.previousPage:
          ShortcutBinding(keyId: LogicalKeyboardKey.pageUp.keyId),
      AppCommandId.goToPage: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyG.keyId,
        primaryModifier: true,
      ),
      AppCommandId.save: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyS.keyId,
        primaryModifier: true,
      ),
      AppCommandId.saveAs: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyS.keyId,
        primaryModifier: true,
        shift: true,
      ),
      AppCommandId.exportPdf: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyE.keyId,
        primaryModifier: true,
      ),
      AppCommandId.openFile: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyO.keyId,
        primaryModifier: true,
      ),
      AppCommandId.newNotebook: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyN.keyId,
        primaryModifier: true,
      ),
      AppCommandId.toggleFullscreen:
          ShortcutBinding(keyId: LogicalKeyboardKey.f11.keyId),
      AppCommandId.toggleSidebar: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyB.keyId,
        primaryModifier: true,
      ),
      AppCommandId.toggleToolbar: ShortcutBinding(
        keyId: LogicalKeyboardKey.backslash.keyId,
        primaryModifier: true,
      ),
      AppCommandId.toggleDarkMode: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyL.keyId,
        primaryModifier: true,
        shift: true,
      ),
      AppCommandId.toggleInputPolicy: ShortcutBinding(
        keyId: LogicalKeyboardKey.keyI.keyId,
        primaryModifier: true,
        shift: true,
      ),
    };
  }

  /// Looks up the current binding for [command].
  ShortcutBinding? bindingFor(AppCommandId command) => _bindings[command];

  /// Returns other commands currently bound to [binding], for conflict warning.
  List<AppCommandId> findConflicts(
    ShortcutBinding binding, {
    AppCommandId? excluding,
  }) {
    return _bindings.entries
        .where(
          (entry) => entry.key != excluding && entry.value == binding,
        )
        .map((entry) => entry.key)
        .toList();
  }

  /// Updates the binding for [command]. Returns any conflicting command IDs.
  List<AppCommandId> setBinding(
    AppCommandId command,
    ShortcutBinding binding,
  ) {
    final conflicts = findConflicts(binding, excluding: command);
    _bindings[command] = binding;
    return conflicts;
  }

  /// Resets all shortcuts to factory defaults.
  void resetToDefaults() {
    _bindings
      ..clear()
      ..addAll(defaultBindings());
  }

  /// Exports the active shortcut profile as formatted JSON.
  String exportProfileJson() {
    final payload = <String, Object?>{
      'schemaVersion': 1,
      'bindings': <String, Object?>{
        for (final entry in _bindings.entries) entry.key.id: entry.value.toJson(),
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Imports bindings from JSON, ignoring unknown command IDs gracefully.
  void importProfileJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Shortcut profile must be a JSON object.');
    }
    final rawBindings = decoded['bindings'];
    if (rawBindings is! Map<String, Object?>) {
      throw const FormatException('Shortcut profile missing "bindings" map.');
    }

    final byId = <String, AppCommandId>{
      for (final cmd in AppCommandId.values) cmd.id: cmd,
    };

    for (final entry in rawBindings.entries) {
      final command = byId[entry.key];
      final value = entry.value;
      if (command != null && value is Map<String, Object?>) {
        _bindings[command] = ShortcutBinding.fromJson(value);
      }
    }
  }
}
