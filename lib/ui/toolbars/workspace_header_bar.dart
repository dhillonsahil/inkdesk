import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inkdesk/app/router.dart';
import 'package:inkdesk/canvas/controllers/viewport_controller.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/canvas/viewport/viewport_models.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ui/shell/workspace_commands.dart';
import 'package:material_ui/material_ui.dart';

/// Top integrated workspace header bar showing navigation, document title,
/// save state, page navigation, zoom & fit controls, view mode, and panels.
class WorkspaceHeaderBar extends ConsumerWidget {
  /// Creates a [WorkspaceHeaderBar].
  const WorkspaceHeaderBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final doc = ref.watch(documentControllerProvider).activeDocument;
    final viewport = ref.watch(viewportControllerProvider);
    final viewportController = ref.read(viewportControllerProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final pages = doc?.pages ?? const <NotebookPage>[];

    return Material(
      color: colorScheme.surface,
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            minimumSize: const Size(34, 34),
            fixedSize: const Size(34, 34),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        child: Container(
          height: AppConstants.headerBarHeight,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: theme.dividerColor),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
          children: [
            IconButton(
              tooltip: 'Back to Home',
              icon: const Icon(Icons.home_outlined, size: 20),
              onPressed: () => context.go(AppRoutes.home),
            ),
            IconButton(
              tooltip: 'Toggle Sidebar',
              icon: Icon(
                workspace.isSidebarOpen
                    ? Icons.view_sidebar
                    : Icons.view_sidebar_outlined,
                size: 20,
              ),
              onPressed: controller.toggleSidebar,
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                workspace.documentKind == DocumentKind.pdfNotebook
                    ? 'PDF'
                    : 'NOTEBOOK',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                workspace.documentTitle,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _SaveStatusPill(saveState: workspace.saveState),
            const SizedBox(width: 10),
            IconButton(
              tooltip: 'Previous Page',
              icon: const Icon(Icons.chevron_left, size: 20),
              onPressed: workspace.currentPageIndex > 0
                  ? () {
                      if (pages.isNotEmpty) {
                        viewportController.goToPage(
                          pages,
                          workspace.currentPageIndex - 1,
                        );
                      } else {
                        controller.previousPage();
                      }
                    }
                  : null,
            ),
            Text(
              workspace.pageCounterLabel,
              style: theme.textTheme.labelMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            IconButton(
              tooltip: 'Next Page',
              icon: const Icon(Icons.chevron_right, size: 20),
              onPressed: workspace.currentPageIndex + 1 < workspace.totalPages
                  ? () {
                      if (pages.isNotEmpty) {
                        viewportController.goToPage(
                          pages,
                          workspace.currentPageIndex + 1,
                        );
                      } else {
                        controller.nextPage();
                      }
                    }
                  : null,
            ),
            IconButton(
              tooltip: doc?.isPageBookmarked(workspace.currentPageIndex) ?? false
                  ? 'Remove Bookmark'
                  : 'Bookmark Page',
              icon: Icon(
                (doc?.isPageBookmarked(workspace.currentPageIndex) ?? false)
                    ? Icons.bookmark
                    : Icons.bookmark_border,
                size: 18,
                color: (doc?.isPageBookmarked(workspace.currentPageIndex) ??
                        false)
                    ? colorScheme.primary
                    : null,
              ),
              onPressed: doc != null
                  ? () => ref
                      .read(documentControllerProvider.notifier)
                      .toggleBookmarkOnPage(workspace.currentPageIndex)
                  : null,
            ),
            const VerticalDivider(width: 12, indent: 10, endIndent: 10),
            IconButton(
              tooltip: 'Zoom Out',
              icon: const Icon(Icons.remove, size: 18),
              onPressed: () {
                if (pages.isNotEmpty) {
                  viewportController.zoomOut(pages);
                } else {
                  controller.zoomOut();
                }
              },
            ),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () {
                if (pages.isNotEmpty) {
                  viewportController.actualSize(pages);
                } else {
                  controller.resetZoom();
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  workspace.zoomPercentageLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Zoom In',
              icon: const Icon(Icons.add, size: 18),
              onPressed: () {
                if (pages.isNotEmpty) {
                  viewportController.zoomIn(pages);
                } else {
                  controller.zoomIn();
                }
              },
            ),
            IconButton(
              tooltip: 'Fit Width',
              icon: const Icon(Icons.fit_screen_outlined, size: 18),
              onPressed: pages.isNotEmpty
                  ? () => viewportController.fitWidth(
                        pages,
                        workspace.currentPageIndex,
                      )
                  : null,
            ),
            IconButton(
              tooltip: 'Fit Page',
              icon: const Icon(Icons.crop_free, size: 18),
              onPressed: pages.isNotEmpty
                  ? () => viewportController.fitPage(
                        pages,
                        workspace.currentPageIndex,
                      )
                  : null,
            ),
            IconButton(
              tooltip: viewport.viewMode == CanvasViewMode.continuousVertical
                  ? 'Switch to Single-Page View'
                  : 'Switch to Continuous Scroll',
              icon: Icon(
                viewport.viewMode == CanvasViewMode.continuousVertical
                    ? Icons.view_day_outlined
                    : Icons.crop_portrait_outlined,
                size: 18,
              ),
              onPressed: pages.isNotEmpty
                  ? () => viewportController.setViewMode(
                        viewport.viewMode == CanvasViewMode.continuousVertical
                            ? CanvasViewMode.singlePage
                            : CanvasViewMode.continuousVertical,
                        pages,
                        workspace.currentPageIndex,
                      )
                  : null,
            ),
            const VerticalDivider(width: 12, indent: 10, endIndent: 10),
            IconButton(
              tooltip: 'Toggle Properties Panel',
              icon: Icon(
                workspace.isPropertiesOpen ? Icons.tune : Icons.tune_outlined,
                size: 20,
              ),
              onPressed: controller.togglePropertiesPanel,
            ),
            IconButton(
              tooltip: workspace.isFullscreen
                  ? 'Exit Distraction-Free Mode'
                  : 'Distraction-Free Mode',
              icon: Icon(
                workspace.isFullscreen
                    ? Icons.fullscreen_exit
                    : Icons.fullscreen,
                size: 20,
              ),
              onPressed: controller.toggleFullscreen,
            ),
            IconButton(
              tooltip: 'Command Palette (Ctrl+K)',
              icon: const Icon(Icons.keyboard_command_key, size: 19),
              onPressed: () =>
                  unawaited(openWorkspaceCommandPalette(context, ref)),
            ),
            IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined, size: 20),
              onPressed: () => unawaited(context.push(AppRoutes.settings)),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _SaveStatusPill extends StatelessWidget {
  const _SaveStatusPill({required this.saveState});

  final SaveState saveState;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final (label, icon, color) = switch (saveState) {
      SaveState.saved => (
          'Saved',
          Icons.check_circle_outline,
          Colors.green.shade600,
        ),
      SaveState.unsavedChanges => (
          'Unsaved',
          Icons.edit_note,
          Colors.amber.shade700,
        ),
      SaveState.saving => (
          'Saving…',
          Icons.sync,
          colorScheme.primary,
        ),
      SaveState.error => (
          'Save Error',
          Icons.error_outline,
          colorScheme.error,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
        color: color.withValues(alpha: 0.08),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
