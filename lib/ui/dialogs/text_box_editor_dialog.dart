import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:material_ui/material_ui.dart';

/// Result returned by [TextBoxEditorDialog].
@immutable
final class TextBoxEditResult {
  /// Creates a [TextBoxEditResult].
  const TextBoxEditResult({
    required this.text,
    required this.fontSize,
    required this.colorValue,
    required this.alignment,
    required this.isBold,
    required this.isItalic,
    required this.isUnderline,
  });

  /// Edited text content.
  final String text;

  /// Font size in page points.
  final double fontSize;

  /// Foreground color ARGB.
  final int colorValue;

  /// Horizontal text alignment.
  final TextBoxAlignment alignment;

  /// Bold toggle.
  final bool isBold;

  /// Italic toggle.
  final bool isItalic;

  /// Underline toggle.
  final bool isUnderline;
}

/// Safe modal dialog for creating or editing a [TextAnnotation] with basic
/// rich formatting (bold, italic, underline, font size, alignment, color).
class TextBoxEditorDialog extends StatefulWidget {
  /// Creates a [TextBoxEditorDialog].
  const TextBoxEditorDialog({
    this.initialText = '',
    this.initialFontSize = 16,
    this.initialColorValue = 0xFF0F172A,
    this.initialAlignment = TextBoxAlignment.left,
    this.initialBold = false,
    this.initialItalic = false,
    this.initialUnderline = false,
    super.key,
  });

  /// Initial plain text.
  final String initialText;

  /// Initial font size.
  final double initialFontSize;

  /// Initial ARGB color.
  final int initialColorValue;

  /// Initial alignment.
  final TextBoxAlignment initialAlignment;

  /// Initial bold state.
  final bool initialBold;

  /// Initial italic state.
  final bool initialItalic;

  /// Initial underline state.
  final bool initialUnderline;

  /// Shows the editor dialog and returns [TextBoxEditResult] if confirmed.
  static Future<TextBoxEditResult?> show(
    BuildContext context, {
    String initialText = '',
    double initialFontSize = 16,
    int initialColorValue = 0xFF0F172A,
    TextBoxAlignment initialAlignment = TextBoxAlignment.left,
    bool initialBold = false,
    bool initialItalic = false,
    bool initialUnderline = false,
  }) {
    return showDialog<TextBoxEditResult>(
      context: context,
      builder: (_) => TextBoxEditorDialog(
        initialText: initialText,
        initialFontSize: initialFontSize,
        initialColorValue: initialColorValue,
        initialAlignment: initialAlignment,
        initialBold: initialBold,
        initialItalic: initialItalic,
        initialUnderline: initialUnderline,
      ),
    );
  }

  @override
  State<TextBoxEditorDialog> createState() => _TextBoxEditorDialogState();
}

class _TextBoxEditorDialogState extends State<TextBoxEditorDialog> {
  late final TextEditingController _textController;
  late double _fontSize;
  late int _colorValue;
  late TextBoxAlignment _alignment;
  late bool _isBold;
  late bool _isItalic;
  late bool _isUnderline;

  static const _colors = <int>[
    0xFF0F172A,
    0xFF2563EB,
    0xFFDC2626,
    0xFF16A34A,
    0xFF9333EA,
    0xFFD97706,
  ];

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialText);
    _fontSize = widget.initialFontSize;
    _colorValue = widget.initialColorValue;
    _alignment = widget.initialAlignment;
    _isBold = widget.initialBold;
    _isItalic = widget.initialItalic;
    _isUnderline = widget.initialUnderline;
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Text Annotation'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Bold',
                  isSelected: _isBold,
                  icon: const Icon(Icons.format_bold),
                  onPressed: () => setState(() => _isBold = !_isBold),
                ),
                IconButton(
                  tooltip: 'Italic',
                  isSelected: _isItalic,
                  icon: const Icon(Icons.format_italic),
                  onPressed: () => setState(() => _isItalic = !_isItalic),
                ),
                IconButton(
                  tooltip: 'Underline',
                  isSelected: _isUnderline,
                  icon: const Icon(Icons.format_underline),
                  onPressed: () => setState(() => _isUnderline = !_isUnderline),
                ),
                const SizedBox(width: 8),
                DropdownButton<double>(
                  value: _fontSize,
                  items: const [12.0, 14.0, 16.0, 20.0, 24.0, 32.0]
                      .map(
                        (s) => DropdownMenuItem<double>(
                          value: s,
                          child: Text('${s.round()} pt'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _fontSize = v);
                    }
                  },
                ),
                const SizedBox(width: 8),
                DropdownButton<TextBoxAlignment>(
                  value: _alignment,
                  items: const [
                    DropdownMenuItem(
                      value: TextBoxAlignment.left,
                      child: Text('Left'),
                    ),
                    DropdownMenuItem(
                      value: TextBoxAlignment.center,
                      child: Text('Center'),
                    ),
                    DropdownMenuItem(
                      value: TextBoxAlignment.right,
                      child: Text('Right'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _alignment = v);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final argb in _colors)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _colorValue = argb),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _colorValue == argb
                              ? Theme.of(context).colorScheme.primary
                              : const Color(0xFF94A3B8),
                          width: _colorValue == argb ? 2.4 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _textController,
              autofocus: true,
              maxLines: 5,
              minLines: 3,
              decoration: const InputDecoration(
                hintText: 'Enter note text…',
                border: OutlineInputBorder(),
              ),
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
            final text = _textController.text.trim();
            if (text.isEmpty) {
              Navigator.of(context).pop();
              return;
            }
            Navigator.of(context).pop(
              TextBoxEditResult(
                text: text,
                fontSize: _fontSize,
                colorValue: _colorValue,
                alignment: _alignment,
                isBold: _isBold,
                isItalic: _isItalic,
                isUnderline: _isUnderline,
              ),
            );
          },
          child: const Text('Save Text'),
        ),
      ],
    );
  }
}
