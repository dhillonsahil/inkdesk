import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/selection/selection_controller.dart';
import 'package:inkdesk/annotations/tools/object_tool_settings.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/tools/ink_tool_settings.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Always-visible horizontal tool options ribbon (inspired by Microsoft Office /
/// Scrble Ink) keeping ink colors, presets, stroke thickness, opacity, pressure,
/// eraser mode, and input policy accessible in a single click.
class InkOptionsRibbon extends ConsumerWidget {
  /// Creates an [InkOptionsRibbon].
  const InkOptionsRibbon({super.key});

  Future<void> _pickCustomColor(
    BuildContext context,
    int initialColor,
    void Function(int argb) onSelected,
  ) async {
    final chosen = await showDialog<int>(
      context: context,
      builder: (_) => _CustomColorDialog(initialColor: initialColor),
    );
    if (chosen != null) {
      onSelected(chosen);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceControllerProvider);
    final toolSettings = ref.watch(inkToolSettingsControllerProvider);
    final toolController = ref.read(inkToolSettingsControllerProvider.notifier);
    final objectSettings = ref.watch(objectToolSettingsControllerProvider);
    final objectController =
        ref.read(objectToolSettingsControllerProvider.notifier);
    final selection = ref.watch(selectionControllerProvider);
    final selectionController = ref.read(selectionControllerProvider.notifier);
    final settings = ref.watch(settingsControllerProvider).settings;
    final settingsController = ref.read(settingsControllerProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Material(
      color: colorScheme.surfaceContainerLow,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: theme.dividerColor),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (workspace.activeTool == InkToolKind.highlighter) ...[
                      const _RibbonLabel(label: 'Highlighter'),
                      const SizedBox(width: 8),
                      for (final argb in InkToolSettingsState.highlighterSwatches)
                        _ColorSwatchDot(
                          argb: argb,
                          selected: toolSettings.highlighterConfig.colorValue ==
                              argb,
                          onTap: () => toolController.setHighlighterColor(argb),
                        ),
                      const VerticalDivider(width: 18, indent: 8, endIndent: 8),
                      _RibbonLabel(
                        label:
                            'Width ${toolSettings.highlighterConfig.baseWidth.round()}pt',
                      ),
                      SizedBox(
                        width: 110,
                        child: Slider(
                          min: 4,
                          max: 48,
                          value: toolSettings.highlighterConfig.baseWidth
                              .clamp(4, 48),
                          onChanged: toolController.setHighlighterWidth,
                        ),
                      ),
                      _RibbonLabel(
                        label:
                            'Opacity ${(toolSettings.highlighterConfig.opacity * 100).round()}%',
                      ),
                      SizedBox(
                        width: 90,
                        child: Slider(
                          min: 0.15,
                          max: 0.8,
                          value: toolSettings.highlighterConfig.opacity
                              .clamp(0.15, 0.8),
                          onChanged: toolController.setHighlighterOpacity,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Straight-Line Highlighter',
                        isSelected:
                            toolSettings.highlighterConfig.straightLineMode,
                        icon: const Icon(Icons.straighten, size: 18),
                        onPressed: () =>
                            toolController.setHighlighterStraightLineMode(
                          enabled:
                              !toolSettings.highlighterConfig.straightLineMode,
                        ),
                      ),
                    ] else if (workspace.activeTool == InkToolKind.eraser) ...[
                      const _RibbonLabel(label: 'Eraser'),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Stroke'),
                        selected: toolSettings.eraserMode == EraserMode.stroke,
                        onSelected: (_) =>
                            toolController.setEraserMode(EraserMode.stroke),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Area'),
                        selected: toolSettings.eraserMode == EraserMode.area,
                        onSelected: (_) =>
                            toolController.setEraserMode(EraserMode.area),
                      ),
                      const VerticalDivider(width: 18, indent: 8, endIndent: 8),
                      _RibbonLabel(
                        label: 'Size ${toolSettings.eraserRadius.round()}pt',
                      ),
                      SizedBox(
                        width: 120,
                        child: Slider(
                          min: 4,
                          max: 48,
                          value: toolSettings.eraserRadius.clamp(4, 48),
                          onChanged: toolController.setEraserRadius,
                        ),
                      ),
                    ] else if (workspace.activeTool == InkToolKind.select) ...[
                      const _RibbonLabel(label: 'Select'),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Box'),
                        selected:
                            selection.selectionMode == SelectionMode.rectangle,
                        onSelected: (_) => selectionController
                            .setSelectionMode(SelectionMode.rectangle),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Lasso'),
                        selected:
                            selection.selectionMode == SelectionMode.lasso,
                        onSelected: (_) => selectionController
                            .setSelectionMode(SelectionMode.lasso),
                      ),
                      if (selection.hasSelection) ...[
                        const VerticalDivider(width: 14, indent: 8, endIndent: 8),
                        const _RibbonLabel(label: 'Recolor'),
                        const SizedBox(width: 6),
                        for (final argb in toolSettings.recentColors)
                          _ColorSwatchDot(
                            argb: argb,
                            selected: false,
                            onTap: () => selectionController.restyleSelected(
                              colorValue: argb,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Duplicate Selection',
                          icon: const Icon(Icons.copy_all_outlined, size: 18),
                          onPressed: selectionController.duplicateSelected,
                        ),
                        IconButton(
                          tooltip: 'Bring to Front',
                          icon: const Icon(Icons.flip_to_front, size: 18),
                          onPressed: selectionController.bringToFront,
                        ),
                        IconButton(
                          tooltip: 'Send to Back',
                          icon: const Icon(Icons.flip_to_back, size: 18),
                          onPressed: selectionController.sendToBack,
                        ),
                        IconButton(
                          tooltip: 'Delete Selection',
                          icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: selectionController.deleteSelected,
                        ),
                      ],
                    ] else if (workspace.activeTool == InkToolKind.shape) ...[
                      const _RibbonLabel(label: 'Shape'),
                      const SizedBox(width: 8),
                      for (final kind in ShapeKind.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: ChoiceChip(
                            label: Text(kind.name),
                            selected: objectSettings.shapeKind == kind,
                            onSelected: (_) =>
                                objectController.setShapeKind(kind),
                          ),
                        ),
                      const VerticalDivider(width: 14, indent: 8, endIndent: 8),
                      for (final argb in toolSettings.recentColors.take(5))
                        _ColorSwatchDot(
                          argb: argb,
                          selected:
                              objectSettings.shapeStrokeColorValue == argb,
                          onTap: () =>
                              objectController.setShapeStrokeColor(argb),
                        ),
                      SizedBox(
                        width: 88,
                        child: Slider(
                          min: 1,
                          max: 16,
                          value: objectSettings.shapeStrokeWidth.clamp(1, 16),
                          onChanged: objectController.setShapeStrokeWidth,
                        ),
                      ),
                    ] else if (workspace.activeTool == InkToolKind.text) ...[
                      const _RibbonLabel(label: 'Text'),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Bold',
                        isSelected: objectSettings.textBold,
                        icon: const Icon(Icons.format_bold, size: 18),
                        onPressed: objectController.toggleTextBold,
                      ),
                      IconButton(
                        tooltip: 'Italic',
                        isSelected: objectSettings.textItalic,
                        icon: const Icon(Icons.format_italic, size: 18),
                        onPressed: objectController.toggleTextItalic,
                      ),
                      IconButton(
                        tooltip: 'Underline',
                        isSelected: objectSettings.textUnderline,
                        icon: const Icon(Icons.format_underline, size: 18),
                        onPressed: objectController.toggleTextUnderline,
                      ),
                      DropdownButtonHideUnderline(
                        child: DropdownButton<double>(
                          value: objectSettings.textFontSize,
                          items: const [12.0, 14.0, 16.0, 20.0, 24.0, 32.0]
                              .map(
                                (s) => DropdownMenuItem(
                                  value: s,
                                  child: Text('${s.round()}pt'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              objectController.setTextFontSize(v);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      const _RibbonLabel(label: 'Click page to add/edit text'),
                    ] else if (workspace.activeTool == InkToolKind.image) ...[
                      const _RibbonLabel(label: 'Image'),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          final doc = ref
                              .read(documentControllerProvider)
                              .activeDocument;
                          if (doc == null || doc.pages.isEmpty) {
                            return;
                          }
                          final page = doc.pages[
                              workspace.currentPageIndex.clamp(
                            0,
                            doc.pages.length - 1,
                          )];
                          final picked = await ref
                              .read(filePickerServiceProvider)
                              .pickImageFile();
                          if (picked != null) {
                            await ref
                                .read(documentControllerProvider.notifier)
                                .insertImageFromFile(
                                  pageId: page.id,
                                  filePath: picked,
                                );
                          }
                        },
                        icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                        label: const Text('Insert Local Image…'),
                      ),
                    ] else ...[
                      // Always show Pen color, presets, and thickness for rapid access!
                      const _RibbonLabel(label: 'Ink'),
                      const SizedBox(width: 8),
                      for (final argb in toolSettings.recentColors)
                        _ColorSwatchDot(
                          argb: argb,
                          selected: toolSettings.penConfig.colorValue == argb,
                          onTap: () => toolController.setPenColor(argb),
                        ),
                      IconButton(
                        tooltip: 'Custom Ink Color',
                        icon: const Icon(Icons.color_lens_outlined, size: 18),
                        onPressed: () => _pickCustomColor(
                          context,
                          toolSettings.penConfig.colorValue,
                          toolController.setPenColor,
                        ),
                      ),
                      const VerticalDivider(width: 14, indent: 8, endIndent: 8),
                      for (final width in const [1.5, 2.8, 5.0, 8.5])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => toolController.setPenWidth(width),
                            child: Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: (toolSettings.penConfig.baseWidth -
                                                width)
                                            .abs() <
                                        0.4
                                    ? colorScheme.primaryContainer
                                    : Colors.transparent,
                              ),
                              child: Container(
                                width: (width * 1.4).clamp(4, 14),
                                height: (width * 1.4).clamp(4, 14),
                                decoration: BoxDecoration(
                                  color: Color(
                                    toolSettings.penConfig.colorValue,
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colorScheme.outlineVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      SizedBox(
                        width: 96,
                        child: Slider(
                          min: 0.5,
                          max: 16,
                          value: toolSettings.penConfig.baseWidth.clamp(0.5, 16),
                          onChanged: toolController.setPenWidth,
                        ),
                      ),
                      _RibbonLabel(
                        label:
                            '${toolSettings.penConfig.baseWidth.toStringAsFixed(1)}pt',
                      ),
                      const VerticalDivider(width: 14, indent: 8, endIndent: 8),
                      for (final preset in InkToolSettingsState.builtInPresets)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              preset.name.split(' ').first,
                              style: theme.textTheme.labelSmall,
                            ),
                            onPressed: () =>
                                toolController.applyPenPreset(preset),
                          ),
                        ),
                      IconButton(
                        tooltip: 'Straight-Line Mode',
                        isSelected: toolSettings.penConfig.straightLineMode,
                        icon: const Icon(Icons.straighten, size: 18),
                        onPressed: () => toolController.setPenStraightLineMode(
                          enabled: !toolSettings.penConfig.straightLineMode,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const VerticalDivider(width: 14, indent: 8, endIndent: 8),
            DropdownButtonHideUnderline(
              child: DropdownButton<InputPolicy>(
                value: settings.inputPolicy,
                isDense: true,
                style: theme.textTheme.labelMedium,
                items: const [
                  DropdownMenuItem(
                    value: InputPolicy.penOnly,
                    child: Text('Input: Pen Only'),
                  ),
                  DropdownMenuItem(
                    value: InputPolicy.penAndMouse,
                    child: Text('Input: Pen + Mouse'),
                  ),
                  DropdownMenuItem(
                    value: InputPolicy.penMouseAndTouch,
                    child: Text('Input: Pen + Mouse + Touch'),
                  ),
                  DropdownMenuItem(
                    value: InputPolicy.touchDrawingEnabled,
                    child: Text('Input: Touch Draw'),
                  ),
                  DropdownMenuItem(
                    value: InputPolicy.touchPanZoomOnly,
                    child: Text('Input: Touch Pan/Zoom'),
                  ),
                ],
                onChanged: (policy) {
                  if (policy != null) {
                    unawaited(settingsController.setInputPolicy(policy));
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RibbonLabel extends StatelessWidget {
  const _RibbonLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
    );
  }
}

class _ColorSwatchDot extends StatelessWidget {
  const _ColorSwatchDot({
    required this.argb,
    required this.selected,
    required this.onTap,
  });

  final int argb;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: InkResponse(
        radius: 14,
        onTap: onTap,
        child: Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: Color(argb),
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? colorScheme.primary : const Color(0xFF94A3B8),
              width: selected ? 2.4 : 1,
            ),
          ),
        ),
      ),
    );
  }
}


class _CustomColorDialog extends StatefulWidget {
  const _CustomColorDialog({required this.initialColor});

  final int initialColor;

  @override
  State<_CustomColorDialog> createState() => _CustomColorDialogState();
}

class _CustomColorDialogState extends State<_CustomColorDialog> {
  late final TextEditingController _hexController;

  static const _palette = <int>[
    0xFF0F172A,
    0xFF334155,
    0xFF64748B,
    0xFF1D4ED8,
    0xFF0284C7,
    0xFF0D9488,
    0xFF15803D,
    0xFF65A30D,
    0xFFCA8A04,
    0xFFEA580C,
    0xFFB91C1C,
    0xFFBE185D,
    0xFF7E22CE,
    0xFF4338CA,
    0xFF78350F,
    0xFFFFFFFF,
  ];

  @override
  void initState() {
    super.initState();
    _hexController = TextEditingController(
      text: (widget.initialColor & 0x00FFFFFF)
          .toRadixString(16)
          .padLeft(6, '0')
          .toUpperCase(),
    );
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select Ink Color'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final argb in _palette)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.of(context).pop(argb),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF94A3B8)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _hexController,
              decoration: const InputDecoration(
                labelText: 'Hex Color (RRGGBB)',
                prefixText: '#',
                border: OutlineInputBorder(),
              ),
              maxLength: 6,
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
            final parsed = int.tryParse(_hexController.text.trim(), radix: 16);
            if (parsed != null) {
              Navigator.of(context).pop(0xFF000000 | parsed);
            } else {
              Navigator.of(context).pop();
            }
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
