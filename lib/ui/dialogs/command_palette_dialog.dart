import 'package:inkdesk/settings/shortcut_registry.dart';
import 'package:material_ui/material_ui.dart';

/// Searchable desktop Command Palette exposing all registered [AppCommandId]
/// actions and their current keyboard shortcuts.
class CommandPaletteDialog extends StatefulWidget {
  /// Creates a [CommandPaletteDialog].
  const CommandPaletteDialog({
    required this.bindings,
    required this.isMacOs,
    super.key,
  });

  /// Active command bindings.
  final Map<AppCommandId, ShortcutBinding> bindings;

  /// Whether macOS labels should be formatted.
  final bool isMacOs;

  /// Shows the palette and returns the chosen [AppCommandId], if any.
  static Future<AppCommandId?> show(
    BuildContext context, {
    required Map<AppCommandId, ShortcutBinding> bindings,
    required bool isMacOs,
  }) {
    return showDialog<AppCommandId>(
      context: context,
      builder: (_) => CommandPaletteDialog(
        bindings: bindings,
        isMacOs: isMacOs,
      ),
    );
  }

  @override
  State<CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<CommandPaletteDialog> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final normalized = _query.trim().toLowerCase();
    final filtered = AppCommandId.values.where((cmd) {
      if (normalized.isEmpty) {
        return true;
      }
      return cmd.label.toLowerCase().contains(normalized) ||
          cmd.category.toLowerCase().contains(normalized) ||
          cmd.id.toLowerCase().contains(normalized);
    }).toList();

    return AlertDialog(
      title: const Text('Command Palette'),
      content: SizedBox(
        width: 480,
        height: 360,
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Type a command (e.g. Export, Eraser, Fit Width)…',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final cmd = filtered[index];
                  final binding = widget.bindings[cmd];
                  return ListTile(
                    dense: true,
                    title: Text(cmd.label),
                    subtitle: Text(cmd.category),
                    trailing: binding == null
                        ? null
                        : Chip(
                            label: Text(
                              binding.formatLabel(isMacOs: widget.isMacOs),
                            ),
                          ),
                    onTap: () => Navigator.of(context).pop(cmd),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// Modal prompt for jumping directly to a 1-based page number.
class GoToPageDialog extends StatefulWidget {
  /// Creates a [GoToPageDialog].
  const GoToPageDialog({
    required this.currentPageNumber,
    required this.totalPages,
    super.key,
  });

  /// Current 1-based page number.
  final int currentPageNumber;

  /// Total page count.
  final int totalPages;

  /// Shows the prompt and returns a zero-based page index if confirmed.
  static Future<int?> show(
    BuildContext context, {
    required int currentPageNumber,
    required int totalPages,
  }) {
    return showDialog<int>(
      context: context,
      builder: (_) => GoToPageDialog(
        currentPageNumber: currentPageNumber,
        totalPages: totalPages,
      ),
    );
  }

  @override
  State<GoToPageDialog> createState() => _GoToPageDialogState();
}

class _GoToPageDialogState extends State<GoToPageDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.currentPageNumber}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Go to Page'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Page Number (1–${widget.totalPages})',
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = int.tryParse(_controller.text.trim());
            if (parsed == null) {
              Navigator.of(context).pop();
              return;
            }
            final zeroBased = (parsed - 1).clamp(0, widget.totalPages - 1);
            Navigator.of(context).pop(zeroBased);
          },
          child: const Text('Jump'),
        ),
      ],
    );
  }
}
