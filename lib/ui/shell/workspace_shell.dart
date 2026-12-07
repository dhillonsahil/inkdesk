import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/annotations/selection/selection_controller.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/diagnostics/performance_overlay.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:inkdesk/settings/controllers/shortcut_controller.dart';
import 'package:inkdesk/settings/shortcut_registry.dart';
import 'package:inkdesk/ui/panels/document_sidebar.dart';
import 'package:inkdesk/ui/panels/properties_panel.dart';
import 'package:inkdesk/ui/shell/workspace_commands.dart';
import 'package:inkdesk/ui/toolbars/ink_options_ribbon.dart';
import 'package:inkdesk/ui/toolbars/tool_rail.dart';
import 'package:inkdesk/ui/toolbars/workspace_header_bar.dart';
import 'package:inkdesk/ui/toolbars/workspace_status_bar.dart';
import 'package:material_ui/material_ui.dart';

/// Main desktop workspace shell framing the header, always-visible ink ribbon,
/// tool rail, collapsible sidebar, canvas area, properties inspector, and
/// status bar, with floating fullscreen exit controls.
class WorkspaceShell extends ConsumerWidget {
  /// Creates a [WorkspaceShell].
  const WorkspaceShell({
    required this.canvasBody,
    super.key,
  });

  /// Central drawing/document viewport widget.
  final Widget canvasBody;

  bool get _isEditingText =>
      FocusManager.instance.primaryFocus?.context?.widget is EditableText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final selectionController = ref.read(selectionControllerProvider.notifier);
    final selectionState = ref.watch(selectionControllerProvider);
    final stylusAdapter = ref.watch(stylusInputAdapterProvider);
    final platform = ref.watch(desktopPlatformInfoProvider);
    final settings = ref.watch(settingsControllerProvider).settings;
    final shortcutState = ref.watch(shortcutControllerProvider);

    void handlePointer(PointerEvent event) {
      final sample = stylusAdapter.fromPointerEvent(event);
      controller.recordPointerKind(sample.pointerKind);
    }

    void runIfNotTyping(VoidCallback action) {
      if (!_isEditingText) {
        action();
      }
    }

    final shortcuts = <ShortcutActivator, VoidCallback>{};
    for (final entry in shortcutState.bindings.entries) {
      final command = entry.key;
      final binding = entry.value;
      final activator = ShortcutState.toActivator(
        binding,
        isMacOs: platform.isMacOs,
      );
      final worksWhenTyping = command == AppCommandId.toggleFullscreen ||
          command == AppCommandId.deselect;
      shortcuts[activator] = () {
        if (command == AppCommandId.deselect) {
          if (workspace.isFullscreen) {
            controller.toggleFullscreen();
          } else if (selectionState.hasSelection) {
            selectionController.clearSelection();
          }
          return;
        }
        if (worksWhenTyping) {
          unawaited(executeWorkspaceCommand(context, ref, command));
        } else {
          runIfNotTyping(
            () => unawaited(executeWorkspaceCommand(context, ref, command)),
          );
        }
      };
    }

    // Standard secondary Delete alias (`Backspace`) and Command Palette (`Ctrl/Cmd+K`).
    shortcuts[const SingleActivator(LogicalKeyboardKey.backspace)] ??=
        () => runIfNotTyping(selectionController.deleteSelected);
    shortcuts[SingleActivator(
      LogicalKeyboardKey.keyK,
      control: !platform.isMacOs,
      meta: platform.isMacOs,
    )] = () => unawaited(openWorkspaceCommandPalette(context, ref));

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: handlePointer,
            onPointerHover: handlePointer,
            onPointerMove: handlePointer,
            child: Column(
              children: [
                if (!workspace.isFullscreen) const WorkspaceHeaderBar(),
                if (!workspace.isFullscreen && workspace.isToolbarVisible)
                  const InkOptionsRibbon(),
                if (workspace.activeError != null)
                  MaterialBanner(
                    backgroundColor:
                        Theme.of(context).colorScheme.errorContainer,
                    content: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          workspace.activeError!.message,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        Text(
                          workspace.activeError!.recoverySuggestion,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        onPressed: controller.clearError,
                        child: const Text('Dismiss'),
                      ),
                    ],
                  ),
                Expanded(
                  child: Stack(
                    children: [
                      Row(
                        children: [
                          if (workspace.isToolbarVisible) const ToolRail(),
                          if (workspace.isSidebarOpen &&
                              !workspace.isFullscreen)
                            const DocumentSidebar(),
                          Expanded(child: canvasBody),
                          if (workspace.isPropertiesOpen &&
                              !workspace.isFullscreen)
                            const PropertiesPanel(),
                        ],
                      ),
                      if (workspace.isFullscreen || !workspace.isToolbarVisible)
                        Positioned(
                          top: 12,
                          right: 16,
                          child: _FloatingExitControls(
                            isFullscreen: workspace.isFullscreen,
                            isToolbarHidden: !workspace.isToolbarVisible,
                            onExitFullscreen: controller.toggleFullscreen,
                            onShowToolbar: controller.toggleToolbar,
                          ),
                        ),
                      if (settings.showPerformanceOverlay)
                        Positioned(
                          top: (workspace.isFullscreen ||
                                  !workspace.isToolbarVisible)
                              ? 58
                              : 10,
                          right: 14,
                          child: const IgnorePointer(
                            child: WorkspaceDiagnosticsHud(),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!workspace.isFullscreen) const WorkspaceStatusBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingExitControls extends StatelessWidget {
  const _FloatingExitControls({
    required this.isFullscreen,
    required this.isToolbarHidden,
    required this.onExitFullscreen,
    required this.onShowToolbar,
  });

  final bool isFullscreen;
  final bool isToolbarHidden;
  final VoidCallback onExitFullscreen;
  final VoidCallback onShowToolbar;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(20),
      color: colorScheme.surface.withValues(alpha: 0.94),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isToolbarHidden)
              TextButton.icon(
                onPressed: onShowToolbar,
                icon: const Icon(Icons.menu_open, size: 16),
                label: const Text('Show Toolbar'),
              ),
            if (isFullscreen)
              TextButton.icon(
                onPressed: onExitFullscreen,
                icon: const Icon(Icons.fullscreen_exit, size: 18),
                label: const Text('Exit Fullscreen (Esc)'),
              ),
          ],
        ),
      ),
    );
  }
}
