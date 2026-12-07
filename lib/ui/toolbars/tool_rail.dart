import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/app/router.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/settings/shortcut_registry.dart';
import 'package:inkdesk/ui/dialogs/export_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Left vertical tool rail housing drawing, selection, navigation, history,
/// save/export, and settings entry points.
class ToolRail extends ConsumerWidget {
  /// Creates a [ToolRail].
  const ToolRail({super.key});

  Future<void> _saveProject(WidgetRef ref) async {
    final docState = ref.read(documentControllerProvider);
    final docController = ref.read(documentControllerProvider.notifier);
    final doc = docState.activeDocument;
    if (doc == null) {
      return;
    }
    if (doc.projectPath != null) {
      await docController.saveActiveDocument();
      return;
    }
    final picker = ref.read(filePickerServiceProvider);
    final picked = await picker.pickSaveProjectPath(suggestedTitle: doc.title);
    if (picked != null) {
      await docController.saveActiveDocumentAs(picked);
    } else {
      await docController.saveActiveDocument();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final docController = ref.read(documentControllerProvider.notifier);
    final registry = ref.watch(commandRegistryProvider);
    final platform = ref.watch(desktopPlatformInfoProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    String tooltipWithShortcut(String title, AppCommandId cmd) {
      final binding = registry.bindingFor(cmd);
      if (binding == null) {
        return title;
      }
      return '$title (${binding.formatLabel(isMacOs: platform.isMacOs)})';
    }

    return Material(
      color: colorScheme.surface,
      child: Container(
        width: AppConstants.toolRailWidth,
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(color: theme.dividerColor),
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    _ToolRailButton(
                      icon: Icons.edit_outlined,
                      label: 'Pen',
                      tooltip: tooltipWithShortcut(
                        'Pen',
                        AppCommandId.activatePen,
                      ),
                      selected: workspace.activeTool == InkToolKind.pen,
                      onPressed: () => controller.selectTool(InkToolKind.pen),
                    ),
                    _ToolRailButton(
                      icon: Icons.brush_outlined,
                      label: 'Highlighter',
                      tooltip: tooltipWithShortcut(
                        'Highlighter',
                        AppCommandId.activateHighlighter,
                      ),
                      selected: workspace.activeTool == InkToolKind.highlighter,
                      onPressed: () =>
                          controller.selectTool(InkToolKind.highlighter),
                    ),
                    _ToolRailButton(
                      icon: Icons.auto_fix_normal_outlined,
                      label: 'Eraser',
                      tooltip: tooltipWithShortcut(
                        'Eraser',
                        AppCommandId.activateEraser,
                      ),
                      selected: workspace.activeTool == InkToolKind.eraser,
                      onPressed: () => controller.selectTool(InkToolKind.eraser),
                    ),
                    _ToolRailButton(
                      icon: Icons.highlight_alt,
                      label: 'Select / Lasso',
                      tooltip: tooltipWithShortcut(
                        'Select / Lasso',
                        AppCommandId.activateSelect,
                      ),
                      selected: workspace.activeTool == InkToolKind.select,
                      onPressed: () => controller.selectTool(InkToolKind.select),
                    ),
                    _ToolRailButton(
                      icon: Icons.text_fields,
                      label: 'Text',
                      tooltip: tooltipWithShortcut(
                        'Text Box',
                        AppCommandId.activateText,
                      ),
                      selected: workspace.activeTool == InkToolKind.text,
                      onPressed: () => controller.selectTool(InkToolKind.text),
                    ),
                    _ToolRailButton(
                      icon: Icons.category_outlined,
                      label: 'Shapes',
                      tooltip: 'Shapes (Rectangle, Ellipse, Line, Arrow)',
                      selected: workspace.activeTool == InkToolKind.shape,
                      onPressed: () => controller.selectTool(InkToolKind.shape),
                    ),
                    _ToolRailButton(
                      icon: Icons.image_outlined,
                      label: 'Image',
                      tooltip: 'Insert Local Image',
                      selected: workspace.activeTool == InkToolKind.image,
                      onPressed: () async {
                        controller.selectTool(InkToolKind.image);
                        final doc =
                            ref.read(documentControllerProvider).activeDocument;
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
                        if (picked == null) {
                          return;
                        }
                        final inserted = await docController.insertImageFromFile(
                          pageId: page.id,
                          filePath: picked,
                        );
                        if (inserted case Failure(:final error)) {
                          if (error is AppError) {
                            controller.reportError(error);
                          }
                        } else {
                          controller.selectTool(InkToolKind.select);
                        }
                      },
                    ),
                    _ToolRailButton(
                      icon: Icons.pan_tool_outlined,
                      label: 'Pan',
                      tooltip: tooltipWithShortcut(
                        'Pan / Navigate',
                        AppCommandId.activatePan,
                      ),
                      selected: workspace.activeTool == InkToolKind.pan,
                      onPressed: () => controller.selectTool(InkToolKind.pan),
                    ),
                    const Divider(indent: 10, endIndent: 10, height: 18),
                    _ToolRailButton(
                      icon: Icons.undo,
                      label: 'Undo',
                      tooltip: tooltipWithShortcut('Undo', AppCommandId.undo),
                      enabled: workspace.canUndo,
                      onPressed: workspace.canUndo ? docController.undo : null,
                    ),
                    _ToolRailButton(
                      icon: Icons.redo,
                      label: 'Redo',
                      tooltip: tooltipWithShortcut('Redo', AppCommandId.redo),
                      enabled: workspace.canRedo,
                      onPressed: workspace.canRedo ? docController.redo : null,
                    ),
                    const Divider(indent: 10, endIndent: 10, height: 18),
                    _ToolRailButton(
                      icon: Icons.save_outlined,
                      label: 'Save Project',
                      tooltip: tooltipWithShortcut('Save', AppCommandId.save),
                      onPressed: () => unawaited(_saveProject(ref)),
                    ),
                    _ToolRailButton(
                      icon: Icons.ios_share_outlined,
                      label: 'Export PDF',
                      tooltip: tooltipWithShortcut(
                        'Export PDF / PNG',
                        AppCommandId.exportPdf,
                      ),
                      onPressed: () {
                        final doc =
                            ref.read(documentControllerProvider).activeDocument;
                        if (doc == null) {
                          controller.reportError(
                            const UnsupportedFeatureError(
                              message: 'No active document to export.',
                              recoverySuggestion:
                                  'Open or create a notebook before exporting.',
                            ),
                          );
                          return;
                        }
                        unawaited(
                          ExportDialog.show(
                            context,
                            document: doc,
                            currentPageIndex: workspace.currentPageIndex,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const Divider(indent: 10, endIndent: 10, height: 8),
            _ToolRailButton(
              icon: Icons.settings_outlined,
              label: 'Settings',
              tooltip: 'Application & Pen/Tablet Settings',
              onPressed: () => unawaited(context.push(AppRoutes.settings)),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _ToolRailButton extends StatelessWidget {
  const _ToolRailButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    this.selected = false,
    this.enabled = true,
    this.onPressed,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool selected;
  final bool enabled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bgColor = selected
        ? colorScheme.primaryContainer
        : Colors.transparent;
    final fgColor = !enabled
        ? colorScheme.onSurface.withValues(alpha: 0.35)
        : selected
            ? colorScheme.onPrimaryContainer
            : colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
      child: IconButton(
        tooltip: tooltip,
        onPressed: enabled ? onPressed : null,
        style: IconButton.styleFrom(
          fixedSize: const Size(42, 40),
          backgroundColor: bgColor,
          foregroundColor: fgColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: selected
                ? BorderSide(
                    color: colorScheme.primary.withValues(alpha: 0.45),
                  )
                : BorderSide.none,
          ),
        ),
        icon: Icon(icon, size: 20),
      ),
    );
  }
}
