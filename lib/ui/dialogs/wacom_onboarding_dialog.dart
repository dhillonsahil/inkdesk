import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/diagnostics/input_diagnostics.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Guided 3-step onboarding and Wacom/stylus hardware calibration helper.
class WacomOnboardingDialog extends ConsumerStatefulWidget {
  /// Creates a [WacomOnboardingDialog].
  const WacomOnboardingDialog({super.key});

  /// Opens the guided Wacom/stylus setup modal.
  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const WacomOnboardingDialog(),
    );
  }

  @override
  ConsumerState<WacomOnboardingDialog> createState() =>
      _WacomOnboardingDialogState();
}

class _WacomOnboardingDialogState extends ConsumerState<WacomOnboardingDialog> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final platform = ref.watch(desktopPlatformInfoProvider);
    final settings = ref.watch(settingsControllerProvider).settings;
    final settingsController = ref.read(settingsControllerProvider.notifier);
    final adapter = ref.watch(stylusInputAdapterProvider);
    final diagnostics = ref.watch(inputDiagnosticsProvider);
    final tracker = ref.read(inputDiagnosticsProvider.notifier);

    void recordPointer(PointerEvent event) {
      final sample = adapter.fromPointerEvent(event);
      tracker.recordSample(
        sample,
        adapterName: adapter.adapterName,
        supportsEnhancedTelemetry: adapter.supportsEnhancedTelemetry,
        activeStrokePoints: 0,
        wasPalmRejected: false,
      );
    }

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.draw_outlined, color: colorScheme.primary),
          const SizedBox(width: 10),
          const Text('Wacom & Stylus Quick Setup'),
        ],
      ),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _StepPill(
                  index: 1,
                  label: 'Local-First',
                  isActive: _step == 0,
                  onTap: () => setState(() => _step = 0),
                ),
                const SizedBox(width: 8),
                _StepPill(
                  index: 2,
                  label: 'Test Pen & Policy',
                  isActive: _step == 1,
                  onTap: () => setState(() => _step = 1),
                ),
                const SizedBox(width: 8),
                _StepPill(
                  index: 3,
                  label: 'Wacom Buttons',
                  isActive: _step == 2,
                  onTap: () => setState(() => _step = 2),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_step == 0) ...[
              Text(
                'Built for Local-First Privacy & Immutable PDFs',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '• Zero cloud accounts, sync, or telemetry — all notebooks and annotations stay strictly on your machine.\n'
                '• Source PDFs are never overwritten: InkDesk saves strokes separately in folder-based .inkdesk projects and flattens only on export.\n'
                '• Automatic local .recovery/ snapshots protect unsaved notes if your session is interrupted.',
              ),
              const SizedBox(height: 12),
              Text(
                'Detected OS: ${platform.platformName}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.primary,
                ),
              ),
            ] else if (_step == 1) ...[
              Text(
                'Live Pen Pressure & Palm Rejection Test',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<InputPolicy>(
                isExpanded: true,
                initialValue: settings.inputPolicy,
                decoration: const InputDecoration(
                  labelText: 'Default Drawing Input Policy',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: InputPolicy.values
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(p.name),
                      ),
                    )
                    .toList(),
                onChanged: (policy) {
                  if (policy != null) {
                    unawaited(settingsController.setInputPolicy(policy));
                  }
                },
              ),
              const SizedBox(height: 12),
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: recordPointer,
                onPointerMove: recordPointer,
                onPointerHover: recordPointer,
                child: Container(
                  height: 96,
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.45,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: theme.dividerColor),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Hover or press with your Wacom pen here',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Pointer: ${diagnostics.pointerKind.name} • '
                        'Pressure: ${diagnostics.pressure.toStringAsFixed(2)} • '
                        'Tilt: (${diagnostics.tiltX.toStringAsFixed(2)}, '
                        '${diagnostics.tiltY.toStringAsFixed(2)}) • '
                        '${diagnostics.eventsPerSecond} Hz',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              Text(
                'Recommended Wacom Center Profile',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '1. Open Wacom Center / Wacom Tablet Properties.\n'
                '2. Add InkDesk under Application-Specific Settings.\n'
                "3. Map Barrel Button 1 -> E (Eraser) or use InkDesk's Hold-for-Temporary-Eraser setting.\n"
                '4. Map Barrel Button 2 -> Space (Hold to Pan) or Ctrl+Z / Cmd+Z (Undo).\n'
                '5. Press Ctrl+K (Cmd+K on macOS) anytime to open the Command Palette.',
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (_step > 0)
          TextButton(
            onPressed: () => setState(() => _step -= 1),
            child: const Text('Back'),
          ),
        if (_step < 2)
          FilledButton(
            onPressed: () => setState(() => _step += 1),
            child: const Text('Next'),
          )
        else
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
      ],
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.index,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  final int index;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isActive
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          '$index. $label',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                color: isActive
                    ? colorScheme.onPrimaryContainer
                    : colorScheme.onSurfaceVariant,
              ),
        ),
      ),
    );
  }
}
