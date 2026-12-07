import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/history/commands/history_command.dart';

/// Bounded, document-scoped undo/redo command stack.
///
/// Preserves history across tool switches and caps retained entries at
/// [maxEntries] to prevent unbounded memory growth during long sessions.
final class HistoryStack {
  /// Creates a [HistoryStack] with an optional [maxEntries] limit.
  HistoryStack({this.maxEntries = AppConstants.maxHistoryEntries})
      : assert(maxEntries > 0, 'maxEntries must be positive');

  /// Maximum number of undo steps retained.
  final int maxEntries;

  final List<HistoryCommand> _undoStack = <HistoryCommand>[];
  final List<HistoryCommand> _redoStack = <HistoryCommand>[];

  /// Whether at least one command can be undone.
  bool get canUndo => _undoStack.isNotEmpty;

  /// Whether at least one command can be redone.
  bool get canRedo => _redoStack.isNotEmpty;

  /// Number of available undo steps.
  int get undoCount => _undoStack.length;

  /// Number of available redo steps.
  int get redoCount => _redoStack.length;

  /// Label of the next command to undo, or `null` if empty.
  String? get nextUndoDescription =>
      _undoStack.isEmpty ? null : _undoStack.last.description;

  /// Label of the next command to redo, or `null` if empty.
  String? get nextRedoDescription =>
      _redoStack.isEmpty ? null : _redoStack.last.description;

  /// Executes [command], appends it to the undo stack, and clears redo history.
  void execute(HistoryCommand command) {
    command.execute();
    _undoStack.add(command);
    _redoStack.clear();
    if (_undoStack.length > maxEntries) {
      _undoStack.removeAt(0);
    }
  }

  /// Undoes the most recent command and pushes it onto the redo stack.
  /// Returns `true` if a command was undone.
  bool undo() {
    if (_undoStack.isEmpty) {
      return false;
    }
    final command = _undoStack.removeLast()..undo();
    _redoStack.add(command);
    return true;
  }

  /// Re-executes the most recently undone command.
  /// Returns `true` if a command was redone.
  bool redo() {
    if (_redoStack.isEmpty) {
      return false;
    }
    final command = _redoStack.removeLast()..execute();
    _undoStack.add(command);
    if (_undoStack.length > maxEntries) {
      _undoStack.removeAt(0);
    }
    return true;
  }

  /// Clears both undo and redo stacks.
  void clear() {
    _undoStack.clear();
    _redoStack.clear();
  }
}
