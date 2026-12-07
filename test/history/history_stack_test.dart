import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/history/commands/history_command.dart';
import 'package:inkdesk/history/history_stack.dart';

final class _AppendTextCommand implements HistoryCommand {
  _AppendTextCommand(this.target, this.token);

  final List<String> target;
  final String token;

  @override
  String get description => 'Append $token';

  @override
  void execute() => target.add(token);

  @override
  void undo() => target.removeLast();
}

void main() {
  group('HistoryStack', () {
    test('executes, undoes, and redoes commands in LIFO order', () {
      final buffer = <String>[];
      final stack = HistoryStack()
        ..execute(_AppendTextCommand(buffer, 'A'))
        ..execute(_AppendTextCommand(buffer, 'B'));

      expect(buffer, <String>['A', 'B']);
      expect(stack.canUndo, isTrue);
      expect(stack.canRedo, isFalse);
      expect(stack.nextUndoDescription, 'Append B');

      expect(stack.undo(), isTrue);
      expect(buffer, <String>['A']);
      expect(stack.canRedo, isTrue);
      expect(stack.nextRedoDescription, 'Append B');

      expect(stack.redo(), isTrue);
      expect(buffer, <String>['A', 'B']);
      expect(stack.canRedo, isFalse);
    });

    test('executing a new command clears redo history', () {
      final buffer = <String>[];
      final stack = HistoryStack()
        ..execute(_AppendTextCommand(buffer, '1'))
        ..execute(_AppendTextCommand(buffer, '2'))
        ..undo();

      expect(stack.canRedo, isTrue);

      stack.execute(_AppendTextCommand(buffer, '3'));
      expect(stack.canRedo, isFalse);
      expect(buffer, <String>['1', '3']);
    });

    test('bounds history size to maxEntries', () {
      final buffer = <String>[];
      final stack = HistoryStack(maxEntries: 3);

      for (var i = 0; i < 5; i++) {
        stack.execute(_AppendTextCommand(buffer, '$i'));
      }

      expect(stack.undoCount, 3);
      expect(stack.undo(), isTrue);
      expect(stack.undo(), isTrue);
      expect(stack.undo(), isTrue);
      expect(stack.undo(), isFalse);
      expect(buffer, <String>['0', '1']);
    });

    test('clear empties both stacks', () {
      final buffer = <String>[];
      final stack = HistoryStack()
        ..execute(_AppendTextCommand(buffer, 'X'))
        ..undo();

      expect(stack.canRedo, isTrue);
      stack.clear();
      expect(stack.canUndo, isFalse);
      expect(stack.canRedo, isFalse);
    });
  });
}
