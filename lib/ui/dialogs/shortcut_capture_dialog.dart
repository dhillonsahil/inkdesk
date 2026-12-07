import 'package:flutter/services.dart';
import 'package:inkdesk/settings/shortcut_registry.dart';
import 'package:material_ui/material_ui.dart';

/// Modal key-capture dialog for rebinding an [AppCommandId] with live
/// conflict detection.
class ShortcutCaptureDialog extends StatefulWidget {
  /// Creates a [ShortcutCaptureDialog].
  const ShortcutCaptureDialog({
    required this.command,
    required this.currentBinding,
    required this.isMacOs,
    required this.onCheckConflicts,
    super.key,
  });

  /// Target command being rebound.
  final AppCommandId command;

  /// Existing binding, if any.
  final ShortcutBinding? currentBinding;

  /// Whether macOS modifier labels (`Cmd`/`Option`) should be displayed.
  final bool isMacOs;

  /// Callback returning conflicting commands for a candidate binding.
  final List<AppCommandId> Function(ShortcutBinding candidate) onCheckConflicts;

  /// Shows the dialog and returns the newly captured [ShortcutBinding].
  static Future<ShortcutBinding?> show(
    BuildContext context, {
    required AppCommandId command,
    required ShortcutBinding? currentBinding,
    required bool isMacOs,
    required List<AppCommandId> Function(ShortcutBinding candidate)
        onCheckConflicts,
  }) {
    return showDialog<ShortcutBinding>(
      context: context,
      builder: (_) => ShortcutCaptureDialog(
        command: command,
        currentBinding: currentBinding,
        isMacOs: isMacOs,
        onCheckConflicts: onCheckConflicts,
      ),
    );
  }

  @override
  State<ShortcutCaptureDialog> createState() => _ShortcutCaptureDialogState();
}

class _ShortcutCaptureDialogState extends State<ShortcutCaptureDialog> {
  ShortcutBinding? _captured;
  List<AppCommandId> _conflicts = const <AppCommandId>[];

  static final Set<LogicalKeyboardKey> _modifierKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
  };

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (_modifierKeys.contains(event.logicalKey)) {
      return KeyEventResult.handled;
    }

    final pressed = HardwareKeyboard.instance.logicalKeysPressed;
    final primary = widget.isMacOs
        ? (pressed.contains(LogicalKeyboardKey.metaLeft) ||
            pressed.contains(LogicalKeyboardKey.metaRight))
        : (pressed.contains(LogicalKeyboardKey.controlLeft) ||
            pressed.contains(LogicalKeyboardKey.controlRight));
    final shift = pressed.contains(LogicalKeyboardKey.shiftLeft) ||
        pressed.contains(LogicalKeyboardKey.shiftRight);
    final alt = pressed.contains(LogicalKeyboardKey.altLeft) ||
        pressed.contains(LogicalKeyboardKey.altRight);

    final candidate = ShortcutBinding(
      keyId: event.logicalKey.keyId,
      primaryModifier: primary,
      shift: shift,
      alt: alt,
    );

    setState(() {
      _captured = candidate;
      _conflicts = widget.onCheckConflicts(candidate);
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final active = _captured ?? widget.currentBinding;
    final label = active?.formatLabel(isMacOs: widget.isMacOs) ?? 'Unassigned';
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      title: Text('Shortcut: ${widget.command.label}'),
      content: SizedBox(
        width: 380,
        child: Focus(
          autofocus: true,
          onKeyEvent: _handleKeyEvent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Press any key combination now:'),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colorScheme.primary),
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              if (_conflicts.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Conflict: already assigned to ${_conflicts.map((c) => c.label).join(', ')}',
                  style: TextStyle(color: colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _captured == null
              ? null
              : () => Navigator.of(context).pop(_captured),
          child: const Text('Assign'),
        ),
      ],
    );
  }
}

/// Helper used by Settings UI to import/export JSON profiles safely.
class ShortcutProfileJsonDialog extends StatefulWidget {
  /// Creates a [ShortcutProfileJsonDialog].
  const ShortcutProfileJsonDialog({
    required this.initialJson,
    required this.isImport,
    super.key,
  });

  /// Initial JSON text.
  final String initialJson;

  /// True for import mode; false for read-only export inspection.
  final bool isImport;

  /// Displays the dialog and returns imported JSON if confirmed.
  static Future<String?> show(
    BuildContext context, {
    required String initialJson,
    required bool isImport,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => ShortcutProfileJsonDialog(
        initialJson: initialJson,
        isImport: isImport,
      ),
    );
  }

  @override
  State<ShortcutProfileJsonDialog> createState() =>
      _ShortcutProfileJsonDialogState();
}

class _ShortcutProfileJsonDialogState extends State<ShortcutProfileJsonDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialJson);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.isImport
            ? 'Import Shortcut Profile JSON'
            : 'Export Shortcut Profile JSON',
      ),
      content: SizedBox(
        width: 520,
        child: TextField(
          controller: _controller,
          readOnly: !widget.isImport,
          maxLines: 14,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (!widget.isImport)
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _controller.text));
              if (context.mounted) {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Shortcut profile copied to clipboard.'),
                  ),
                );
              }
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy JSON'),
          )
        else
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_controller.text),
            child: const Text('Import Profile'),
          ),
      ],
    );
  }
}
