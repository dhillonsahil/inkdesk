/// Command pattern contract for reversible document mutations.
abstract interface class HistoryCommand {
  /// Concise human-readable description (e.g. "Add stroke", "Delete selection").
  String get description;

  /// Executes or re-executes the mutation.
  void execute();

  /// Reverts the mutation cleanly.
  void undo();
}
