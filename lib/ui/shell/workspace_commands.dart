import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inkdesk/annotations/selection/selection_controller.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/app/router.dart';
import 'package:inkdesk/canvas/controllers/viewport_controller.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:inkdesk/settings/controllers/shortcut_controller.dart';
import 'package:inkdesk/settings/shortcut_registry.dart';
import 'package:inkdesk/ui/dialogs/command_palette_dialog.dart';
import 'package:inkdesk/ui/dialogs/export_dialog.dart';
import 'package:inkdesk/ui/dialogs/new_notebook_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the searchable Command Palette and executes the selected command.
Future<void> openWorkspaceCommandPalette(
  BuildContext context,
  WidgetRef ref,
) async {
  final shortcutState = ref.read(shortcutControllerProvider);
  final platform = ref.read(desktopPlatformInfoProvider);
  final chosen = await CommandPaletteDialog.show(
    context,
    bindings: shortcutState.bindings,
    isMacOs: platform.isMacOs,
  );
  if (chosen != null && context.mounted) {
    await executeWorkspaceCommand(context, ref, chosen);
  }
}

/// Dispatches an [AppCommandId] against the active workspace, document,
/// viewport, selection, and settings controllers.
Future<void> executeWorkspaceCommand(
  BuildContext context,
  WidgetRef ref,
  AppCommandId command,
) async {
  final workspaceController = ref.read(workspaceControllerProvider.notifier);
  final workspace = ref.read(workspaceControllerProvider);
  final docController = ref.read(documentControllerProvider.notifier);
  final doc = ref.read(documentControllerProvider).activeDocument;
  final pages = doc?.pages ?? const <NotebookPage>[];
  final viewportController = ref.read(viewportControllerProvider.notifier);
  final selectionController = ref.read(selectionControllerProvider.notifier);
  final settingsController = ref.read(settingsControllerProvider.notifier);

  NotebookPage? activePage() {
    if (pages.isEmpty) {
      return null;
    }
    final safeIndex = workspace.currentPageIndex.clamp(0, pages.length - 1);
    return pages[safeIndex];
  }

  switch (command) {
    case AppCommandId.activatePen:
      workspaceController.selectTool(InkToolKind.pen);
    case AppCommandId.activateHighlighter:
      workspaceController.selectTool(InkToolKind.highlighter);
    case AppCommandId.activateEraser:
      workspaceController.selectTool(InkToolKind.eraser);
    case AppCommandId.activateSelect:
      workspaceController.selectTool(InkToolKind.select);
    case AppCommandId.activatePan:
      workspaceController.selectTool(InkToolKind.pan);
    case AppCommandId.activateText:
      workspaceController.selectTool(InkToolKind.text);
    case AppCommandId.undo:
      docController.undo();
    case AppCommandId.redo:
      docController.redo();
    case AppCommandId.deleteSelection:
      selectionController.deleteSelected();
    case AppCommandId.duplicateSelection:
      selectionController.duplicateSelected();
    case AppCommandId.copy:
      selectionController.copySelected();
    case AppCommandId.paste:
      final page = activePage();
      if (page != null) {
        selectionController.pasteOntoPage(page);
      }
    case AppCommandId.cut:
      selectionController.cutSelected();
    case AppCommandId.selectAll:
      final page = activePage();
      if (page != null) {
        selectionController.selectAllOnPage(page);
      }
    case AppCommandId.deselect:
      selectionController.clearSelection();
    case AppCommandId.zoomIn:
      viewportController.zoomIn(pages);
    case AppCommandId.zoomOut:
      viewportController.zoomOut(pages);
    case AppCommandId.fitPage:
      viewportController.fitPage(pages, workspace.currentPageIndex);
    case AppCommandId.fitWidth:
      viewportController.fitWidth(pages, workspace.currentPageIndex);
    case AppCommandId.actualSize:
      viewportController.actualSize(pages);
    case AppCommandId.nextPage:
      if (pages.isNotEmpty) {
        viewportController.goToPage(
          pages,
          (workspace.currentPageIndex + 1).clamp(0, pages.length - 1),
        );
      } else {
        workspaceController.nextPage();
      }
    case AppCommandId.previousPage:
      if (pages.isNotEmpty) {
        viewportController.goToPage(
          pages,
          (workspace.currentPageIndex - 1).clamp(0, pages.length - 1),
        );
      } else {
        workspaceController.previousPage();
      }
    case AppCommandId.goToPage:
      if (pages.isNotEmpty && context.mounted) {
        final chosenIndex = await GoToPageDialog.show(
          context,
          currentPageNumber: workspace.currentPageIndex + 1,
          totalPages: pages.length,
        );
        if (chosenIndex != null) {
          viewportController.goToPage(pages, chosenIndex);
        }
      }
    case AppCommandId.save:
      if (doc != null) {
        if (doc.projectPath == null || doc.projectPath!.isEmpty) {
          await _saveAsFlow(context, ref, doc);
        } else {
          await docController.saveActiveDocument();
        }
      }
    case AppCommandId.saveAs:
      if (doc != null) {
        await _saveAsFlow(context, ref, doc);
      }
    case AppCommandId.exportPdf:
      if (doc != null && context.mounted) {
        await ExportDialog.show(
          context,
          document: doc,
          currentPageIndex: workspace.currentPageIndex,
        );
      }
    case AppCommandId.openFile:
      final picker = ref.read(filePickerServiceProvider);
      final pdfPath = await picker.pickPdfFile();
      if (pdfPath != null) {
        final result = await docController.openPdfFile(pdfPath);
        if (result.isSuccess && context.mounted) {
          context.go(AppRoutes.pdfNotebook);
        }
      }
    case AppCommandId.newNotebook:
      if (context.mounted) {
        final config = await NewNotebookDialog.show(context);
        if (config != null) {
          await docController.createCustomNotebook(
            title: config.title,
            template: config.template,
            background: config.background,
            pageWidth: config.pageWidth,
            pageHeight: config.pageHeight,
          );
          if (context.mounted) {
            context.go(AppRoutes.customNotebook);
          }
        }
      }
    case AppCommandId.toggleFullscreen:
      workspaceController.toggleFullscreen();
    case AppCommandId.toggleSidebar:
      workspaceController.toggleSidebar();
    case AppCommandId.toggleToolbar:
      workspaceController.toggleToolbar();
    case AppCommandId.toggleDarkMode:
      await settingsController.toggleDarkMode();
    case AppCommandId.toggleInputPolicy:
      await settingsController.cycleInputPolicy();
  }
}

Future<void> _saveAsFlow(
  BuildContext context,
  WidgetRef ref,
  InkDocument doc,
) async {
  final picker = ref.read(filePickerServiceProvider);
  final destination = await picker.pickSaveProjectPath(
    suggestedTitle: doc.title,
  );
  if (destination != null) {
    await ref
        .read(documentControllerProvider.notifier)
        .saveActiveDocumentAs(destination);
  }
}
