import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Bottom workspace status bar displaying active tool, page count, zoom,
/// save state, input device indicator, and error status.
class WorkspaceStatusBar extends ConsumerWidget {
  /// Creates a [WorkspaceStatusBar].
  const WorkspaceStatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceControllerProvider);
    final controller = ref.read(workspaceControllerProvider.notifier);
    final settings = ref.watch(settingsControllerProvider).settings;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Material(
      color: colorScheme.surface,
      child: Container(
        height: AppConstants.statusBarHeight,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: theme.dividerColor),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            _StatusChip(
              icon: Icons.build_circle_outlined,
              label: 'Tool: ${_formatTool(workspace.activeTool)}',
            ),
            const SizedBox(width: 14),
            _StatusChip(
              icon: Icons.description_outlined,
              label: 'Page ${workspace.pageCounterLabel}',
            ),
            const SizedBox(width: 14),
            _StatusChip(
              icon: Icons.zoom_in_outlined,
              label: workspace.zoomPercentageLabel,
            ),
            const Spacer(),
            _StatusChip(
              icon: _pointerIcon(workspace.lastInputDevice),
              label:
                  'Input: ${_formatPointer(workspace.lastInputDevice)} (${_formatPolicy(settings.inputPolicy)})',
            ),
            const SizedBox(width: 14),
            if (workspace.activeError != null)
              InkWell(
                onTap: controller.clearError,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 14,
                      color: colorScheme.error,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      workspace.activeError!.message,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.error,
                      ),
                    ),
                  ],
                ),
              )
            else
              const _StatusChip(
                icon: Icons.verified_user_outlined,
                label: 'Local-Only',
              ),
          ],
        ),
      ),
    );
  }

  static String _formatTool(InkToolKind tool) => switch (tool) {
        InkToolKind.pen => 'Pen',
        InkToolKind.highlighter => 'Highlighter',
        InkToolKind.eraser => 'Eraser',
        InkToolKind.select => 'Select',
        InkToolKind.pan => 'Pan',
        InkToolKind.text => 'Text',
        InkToolKind.shape => 'Shape',
        InkToolKind.image => 'Image',
      };

  static IconData _pointerIcon(PointerKind kind) => switch (kind) {
        PointerKind.stylus => Icons.draw_outlined,
        PointerKind.eraserTip => Icons.auto_fix_normal_outlined,
        PointerKind.touch => Icons.touch_app_outlined,
        PointerKind.mouse => Icons.mouse_outlined,
        PointerKind.trackpad => Icons.laptop_mac_outlined,
        PointerKind.unknown => Icons.sensors_outlined,
      };

  static String _formatPointer(PointerKind kind) => switch (kind) {
        PointerKind.stylus => 'Stylus',
        PointerKind.eraserTip => 'Eraser Tip',
        PointerKind.touch => 'Touch',
        PointerKind.mouse => 'Mouse',
        PointerKind.trackpad => 'Trackpad',
        PointerKind.unknown => 'Ready',
      };

  static String _formatPolicy(InputPolicy policy) => switch (policy) {
        InputPolicy.penOnly => 'Pen Only',
        InputPolicy.penAndMouse => 'Pen + Mouse',
        InputPolicy.penMouseAndTouch => 'Pen + Mouse + Touch',
        InputPolicy.touchDrawingEnabled => 'Touch Enabled',
        InputPolicy.touchPanZoomOnly => 'Touch Pan/Zoom',
      };
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
