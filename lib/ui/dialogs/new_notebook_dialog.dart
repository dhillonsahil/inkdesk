import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:material_ui/material_ui.dart';

/// Configuration returned by [NewNotebookDialog].
@immutable
final class NewNotebookConfig {
  /// Creates a [NewNotebookConfig].
  const NewNotebookConfig({
    required this.title,
    required this.template,
    required this.background,
    required this.pageWidth,
    required this.pageHeight,
  });

  /// User-provided notebook title.
  final String title;

  /// Initial page ruling/grid template.
  final PageTemplateKind template;

  /// Initial paper background preset.
  final PageBackgroundPreset background;

  /// Page width in 72-DPI points.
  final double pageWidth;

  /// Page height in 72-DPI points.
  final double pageHeight;
}

enum _PaperSizeOption {
  a4Portrait('A4 Portrait', AppConstants.a4WidthPt, AppConstants.a4HeightPt),
  a4Landscape('A4 Landscape', AppConstants.a4HeightPt, AppConstants.a4WidthPt),
  letterPortrait(
    'US Letter Portrait',
    AppConstants.letterWidthPt,
    AppConstants.letterHeightPt,
  ),
  letterLandscape(
    'US Letter Landscape',
    AppConstants.letterHeightPt,
    AppConstants.letterWidthPt,
  );

  const _PaperSizeOption(this.label, this.width, this.height);

  final String label;
  final double width;
  final double height;
}

/// Modal dialog for creating a new Custom Notebook with configurable title,
/// page dimensions, ruling/grid template, and paper color.
class NewNotebookDialog extends StatefulWidget {
  /// Creates a [NewNotebookDialog].
  const NewNotebookDialog({super.key});

  /// Displays the dialog and returns [NewNotebookConfig] if confirmed.
  static Future<NewNotebookConfig?> show(BuildContext context) {
    return showDialog<NewNotebookConfig>(
      context: context,
      builder: (_) => const NewNotebookDialog(),
    );
  }

  @override
  State<NewNotebookDialog> createState() => _NewNotebookDialogState();
}

class _NewNotebookDialogState extends State<NewNotebookDialog> {
  final TextEditingController _titleController = TextEditingController(
    text: 'Untitled Notebook',
  );
  _PaperSizeOption _paperSize = _PaperSizeOption.a4Portrait;
  PageTemplateKind _template = PageTemplateKind.ruledMedium;
  PageBackgroundPreset _background = PageBackgroundPreset.offWhiteCream;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('New Custom Notebook'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Notebook Title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<_PaperSizeOption>(
              initialValue: _paperSize,
              decoration: const InputDecoration(
                labelText: 'Page Size & Orientation',
                border: OutlineInputBorder(),
              ),
              items: _PaperSizeOption.values
                  .map(
                    (option) => DropdownMenuItem(
                      value: option,
                      child: Text(option.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _paperSize = value);
                }
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<PageTemplateKind>(
              initialValue: _template,
              decoration: const InputDecoration(
                labelText: 'Page Template',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: PageTemplateKind.blank,
                  child: Text('Blank'),
                ),
                DropdownMenuItem(
                  value: PageTemplateKind.ruledNarrow,
                  child: Text('Ruled — Narrow'),
                ),
                DropdownMenuItem(
                  value: PageTemplateKind.ruledMedium,
                  child: Text('Ruled — Medium'),
                ),
                DropdownMenuItem(
                  value: PageTemplateKind.ruledWide,
                  child: Text('Ruled — Wide'),
                ),
                DropdownMenuItem(
                  value: PageTemplateKind.graph,
                  child: Text('Graph Grid'),
                ),
                DropdownMenuItem(
                  value: PageTemplateKind.dotGrid,
                  child: Text('Dot Grid'),
                ),
                DropdownMenuItem(
                  value: PageTemplateKind.cornell,
                  child: Text('Cornell Notes'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _template = value);
                }
              },
            ),
            const SizedBox(height: 16),
            Text(
              'Paper Color',
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final preset in const [
                  PageBackgroundPreset.white,
                  PageBackgroundPreset.offWhiteCream,
                  PageBackgroundPreset.lightGray,
                  PageBackgroundPreset.darkGray,
                  PageBackgroundPreset.black,
                ])
                  ChoiceChip(
                    selected: _background == preset,
                    avatar: CircleAvatar(
                      backgroundColor: Color(preset.defaultArgb),
                    ),
                    label: Text(preset.label),
                    onSelected: (_) => setState(() => _background = preset),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(context).pop(
              NewNotebookConfig(
                title: _titleController.text.trim().isEmpty
                    ? 'Untitled Notebook'
                    : _titleController.text.trim(),
                template: _template,
                background: _background,
                pageWidth: _paperSize.width,
                pageHeight: _paperSize.height,
              ),
            );
          },
          child: const Text('Create Notebook'),
        ),
      ],
    );
  }
}
