import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/annotations/selection/selection_controller.dart';
import 'package:inkdesk/canvas/controllers/viewport_controller.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/canvas/viewport/viewport_models.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/tools/ink_tool_settings.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:inkdesk/templates/custom_template_store.dart';
import 'package:material_ui/material_ui.dart';

/// Collapsible right contextual inspector showing active brush/highlighter/
/// eraser options, page template/color settings, and input policy controls.
class PropertiesPanel extends ConsumerWidget {
  /// Creates a [PropertiesPanel].
  const PropertiesPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceControllerProvider);
    final doc = ref.watch(documentControllerProvider).activeDocument;
    final docController = ref.read(documentControllerProvider.notifier);
    final viewport = ref.watch(viewportControllerProvider);
    final viewportController = ref.read(viewportControllerProvider.notifier);
    final toolSettings = ref.watch(inkToolSettingsControllerProvider);
    final toolSettingsController =
        ref.read(inkToolSettingsControllerProvider.notifier);
    final selectionState = ref.watch(selectionControllerProvider);
    final selectionController = ref.read(selectionControllerProvider.notifier);
    final settingsState = ref.watch(settingsControllerProvider);
    final settingsController = ref.read(settingsControllerProvider.notifier);
    final customTemplates = ref.watch(customTemplateControllerProvider);
    final customTemplateController =
        ref.read(customTemplateControllerProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final pages = doc?.pages ?? const <NotebookPage>[];
    final activePage = pages.isNotEmpty
        ? pages[workspace.currentPageIndex.clamp(0, pages.length - 1)]
        : null;
    final isCustomNotebook = doc?.kind == DocumentKind.customNotebook;

    return Material(
      color: colorScheme.surface,
      child: Container(
        width: AppConstants.propertiesPanelWidth,
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: theme.dividerColor),
          ),
        ),
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Text(
              'Inspector',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            if (selectionState.hasSelection)
              _SelectionPropertiesCard(
                selectionState: selectionState,
                selectionController: selectionController,
                recentColors: toolSettings.recentColors,
              )
            else if (workspace.activeTool == InkToolKind.pen)
              _PenOptionsCard(
                toolSettings: toolSettings,
                controller: toolSettingsController,
              )
            else if (workspace.activeTool == InkToolKind.highlighter)
              _HighlighterOptionsCard(
                toolSettings: toolSettings,
                controller: toolSettingsController,
              )
            else if (workspace.activeTool == InkToolKind.eraser)
              _EraserOptionsCard(
                toolSettings: toolSettings,
                controller: toolSettingsController,
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Active Tool',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        workspace.activeTool.name.toUpperCase(),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 10),
            if (activePage != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Page ${activePage.index + 1} Settings',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (isCustomNotebook) ...[
                        InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Template',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<PageTemplateKind>(
                              value: activePage.template,
                              isExpanded: true,
                              isDense: true,
                              items: const [
                                DropdownMenuItem(
                                  value: PageTemplateKind.blank,
                                  child: Text('Blank'),
                                ),
                                DropdownMenuItem(
                                  value: PageTemplateKind.ruledNarrow,
                                  child: Text('Ruled (Narrow)'),
                                ),
                                DropdownMenuItem(
                                  value: PageTemplateKind.ruledMedium,
                                  child: Text('Ruled (Medium)'),
                                ),
                                DropdownMenuItem(
                                  value: PageTemplateKind.ruledWide,
                                  child: Text('Ruled (Wide)'),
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
                                  child: Text('Cornell'),
                                ),
                              ],
                              onChanged: (template) {
                                if (template != null) {
                                  docController.updatePageAppearance(
                                    activePage.index,
                                    template: template,
                                  );
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Paper Color',
                          style: theme.textTheme.labelSmall,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final preset in const [
                              PageBackgroundPreset.white,
                              PageBackgroundPreset.offWhiteCream,
                              PageBackgroundPreset.lightGray,
                              PageBackgroundPreset.darkGray,
                              PageBackgroundPreset.black,
                            ])
                              Tooltip(
                                message: preset.label,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () =>
                                      docController.updatePageAppearance(
                                    activePage.index,
                                    backgroundPreset: preset,
                                  ),
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: Color(preset.defaultArgb),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: activePage.backgroundPreset ==
                                                preset
                                            ? colorScheme.primary
                                            : const Color(0xFF94A3B8),
                                        width: activePage.backgroundPreset ==
                                                preset
                                            ? 2.2
                                            : 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final name = await _SaveTemplateNameDialog.show(
                              context,
                              initialName: activePage.template.name,
                            );
                            if (name != null) {
                              await customTemplateController.saveFromPage(
                                name: name,
                                page: activePage,
                              );
                            }
                          },
                          icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                          label: const Text('Save as Custom Template'),
                        ),
                        if (customTemplates.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Saved Templates',
                            style: theme.textTheme.labelSmall,
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final tmpl in customTemplates)
                                InputChip(
                                  label: Text(tmpl.name),
                                  onPressed: () =>
                                      docController.updatePageAppearance(
                                    activePage.index,
                                    template: tmpl.templateKind,
                                    backgroundPreset: tmpl.backgroundPreset,
                                    backgroundColorValue:
                                        tmpl.backgroundColorValue,
                                  ),
                                  onDeleted: () => unawaited(
                                    customTemplateController
                                        .deleteTemplate(tmpl.id),
                                  ),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => docController.rotatePage(
                                activePage.index,
                                clockwise: false,
                              ),
                              icon: const Icon(Icons.rotate_left, size: 16),
                              label: const Text('90°'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  docController.rotatePage(activePage.index),
                              icon: const Icon(Icons.rotate_right, size: 16),
                              label: const Text('90°'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SegmentedButton<CanvasViewMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: CanvasViewMode.continuousVertical,
                            label: Text('Scroll'),
                          ),
                          ButtonSegment(
                            value: CanvasViewMode.singlePage,
                            label: Text('Single'),
                          ),
                        ],
                        selected: <CanvasViewMode>{viewport.viewMode},
                        onSelectionChanged: (selection) {
                          viewportController.setViewMode(
                            selection.first,
                            pages,
                            workspace.currentPageIndex,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stylus & Palm Rejection',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<InputPolicy>(
                      initialValue: settingsState.settings.inputPolicy,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Input Policy',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: InputPolicy.values
                          .map(
                            (policy) => DropdownMenuItem<InputPolicy>(
                              value: policy,
                              child: Text(_policyLabel(policy)),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          unawaited(settingsController.setInputPolicy(value));
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('Palm Rejection'),
                      subtitle: const Text('Ignore touch while stylus active'),
                      value: settingsState.settings.palmRejectionEnabled,
                      onChanged: (enabled) =>
                          settingsController.setPalmRejection(enabled: enabled),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _policyLabel(InputPolicy policy) => switch (policy) {
        InputPolicy.penOnly => 'Pen Only',
        InputPolicy.penAndMouse => 'Pen & Mouse',
        InputPolicy.penMouseAndTouch => 'Pen, Mouse & Touch',
        InputPolicy.touchDrawingEnabled => 'Touch Drawing Enabled',
        InputPolicy.touchPanZoomOnly => 'Touch Pan/Zoom Only',
      };
}

class _PenOptionsCard extends StatelessWidget {
  const _PenOptionsCard({
    required this.toolSettings,
    required this.controller,
  });

  final InkToolSettingsState toolSettings;
  final InkToolSettingsController controller;

  @override
  Widget build(BuildContext context) {
    final pen = toolSettings.penConfig;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pen Tool',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in InkToolSettingsState.builtInPresets)
                  ActionChip(
                    label: Text(preset.name),
                    onPressed: () => controller.applyPenPreset(preset),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text('Color Swatches', style: theme.textTheme.labelSmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final argb in toolSettings.recentColors)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => controller.setPenColor(argb),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: pen.colorValue == argb
                              ? colorScheme.primary
                              : const Color(0xFF94A3B8),
                          width: pen.colorValue == argb ? 2.4 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(child: Text('Thickness')),
                Text('${pen.baseWidth.toStringAsFixed(1)} pt'),
              ],
            ),
            Slider(
              min: 0.5,
              max: 16,
              value: pen.baseWidth.clamp(0.5, 16),
              onChanged: controller.setPenWidth,
            ),
            Row(
              children: [
                const Expanded(child: Text('Opacity')),
                Text('${(pen.opacity * 100).round()}%'),
              ],
            ),
            Slider(
              min: 0.1,
              max: 1,
              value: pen.opacity.clamp(0.1, 1),
              onChanged: controller.setPenOpacity,
            ),
            DropdownButtonFormField<PressureBehavior>(
              initialValue: pen.pressureBehavior,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Pressure Mode',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: const [
                DropdownMenuItem(
                  value: PressureBehavior.fixedWidth,
                  child: Text('Fixed Width'),
                ),
                DropdownMenuItem(
                  value: PressureBehavior.pressureWidth,
                  child: Text('Pressure Width'),
                ),
                DropdownMenuItem(
                  value: PressureBehavior.pressureOpacity,
                  child: Text('Pressure Opacity'),
                ),
                DropdownMenuItem(
                  value: PressureBehavior.pressureWidthAndOpacity,
                  child: Text('Pressure Width + Opacity'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  controller.setPenPressureBehavior(value);
                }
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Text('Smoothing')),
                Text('${(pen.smoothingStrength * 100).round()}%'),
              ],
            ),
            Slider(
              value: pen.smoothingStrength.clamp(0, 1),
              onChanged: controller.setPenSmoothing,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Straight-Line Mode'),
              value: pen.straightLineMode,
              onChanged: (v) =>
                  controller.setPenStraightLineMode(enabled: v),
            ),
          ],
        ),
      ),
    );
  }
}

class _HighlighterOptionsCard extends StatelessWidget {
  const _HighlighterOptionsCard({
    required this.toolSettings,
    required this.controller,
  });

  final InkToolSettingsState toolSettings;
  final InkToolSettingsController controller;

  @override
  Widget build(BuildContext context) {
    final hl = toolSettings.highlighterConfig;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Highlighter Tool',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final argb in InkToolSettingsState.highlighterSwatches)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => controller.setHighlighterColor(argb),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: hl.colorValue == argb
                              ? colorScheme.primary
                              : const Color(0xFF94A3B8),
                          width: hl.colorValue == argb ? 2.4 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(child: Text('Width')),
                Text('${hl.baseWidth.toStringAsFixed(0)} pt'),
              ],
            ),
            Slider(
              min: 4,
              max: 48,
              value: hl.baseWidth.clamp(4, 48),
              onChanged: controller.setHighlighterWidth,
            ),
            Row(
              children: [
                const Expanded(child: Text('Opacity')),
                Text('${(hl.opacity * 100).round()}%'),
              ],
            ),
            Slider(
              min: 0.15,
              max: 0.8,
              value: hl.opacity.clamp(0.15, 0.8),
              onChanged: controller.setHighlighterOpacity,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Straight-Line Mode'),
              value: hl.straightLineMode,
              onChanged: (v) =>
                  controller.setHighlighterStraightLineMode(enabled: v),
            ),
          ],
        ),
      ),
    );
  }
}

class _EraserOptionsCard extends StatelessWidget {
  const _EraserOptionsCard({
    required this.toolSettings,
    required this.controller,
  });

  final InkToolSettingsState toolSettings;
  final InkToolSettingsController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Eraser Tool',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<EraserMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: EraserMode.stroke,
                  label: Text('Stroke'),
                ),
                ButtonSegment(
                  value: EraserMode.area,
                  label: Text('Area'),
                ),
              ],
              selected: <EraserMode>{toolSettings.eraserMode},
              onSelectionChanged: (sel) => controller.setEraserMode(sel.first),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(child: Text('Eraser Radius')),
                Text('${toolSettings.eraserRadius.toStringAsFixed(0)} pt'),
              ],
            ),
            Slider(
              min: 4,
              max: 48,
              value: toolSettings.eraserRadius.clamp(4, 48),
              onChanged: controller.setEraserRadius,
            ),
          ],
        ),
      ),
    );
  }
}


class _SelectionPropertiesCard extends StatelessWidget {
  const _SelectionPropertiesCard({
    required this.selectionState,
    required this.selectionController,
    required this.recentColors,
  });

  final SelectionState selectionState;
  final SelectionController selectionController;
  final List<int> recentColors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Selection (${selectionState.selectedIds.length})',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final argb in recentColors)
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () =>
                        selectionController.restyleSelected(colorValue: argb),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF94A3B8)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                OutlinedButton(
                  onPressed: selectionController.duplicateSelected,
                  child: const Text('Duplicate'),
                ),
                OutlinedButton(
                  onPressed: selectionController.bringToFront,
                  child: const Text('Front'),
                ),
                OutlinedButton(
                  onPressed: selectionController.sendToBack,
                  child: const Text('Back'),
                ),
                if (selectionState.selectedIds.length >= 2)
                  OutlinedButton(
                    onPressed: selectionController.groupSelected,
                    child: const Text('Group'),
                  ),
                OutlinedButton(
                  onPressed: selectionController.ungroupSelected,
                  child: const Text('Ungroup'),
                ),
                OutlinedButton(
                  onPressed: selectionController.deleteSelected,
                  child: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SaveTemplateNameDialog extends StatefulWidget {
  const _SaveTemplateNameDialog({required this.initialName});

  final String initialName;

  static Future<String?> show(
    BuildContext context, {
    required String initialName,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _SaveTemplateNameDialog(initialName: initialName),
    );
  }

  @override
  State<_SaveTemplateNameDialog> createState() =>
      _SaveTemplateNameDialogState();
}

class _SaveTemplateNameDialogState extends State<_SaveTemplateNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.initialName} Preset',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save Custom Page Template'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Template Name',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
