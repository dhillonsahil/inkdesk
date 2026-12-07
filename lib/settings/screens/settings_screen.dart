import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/app/router.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/diagnostics/input_diagnostics.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:inkdesk/settings/controllers/shortcut_controller.dart';
import 'package:inkdesk/settings/models/app_settings.dart';
import 'package:inkdesk/settings/shortcut_registry.dart';
import 'package:inkdesk/ui/dialogs/shortcut_capture_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Application settings screen organized into General, Canvas, Input,
/// Pen / Wacom Tablet, Files, Export, and Advanced sections.
class SettingsScreen extends ConsumerStatefulWidget {
  /// Creates a [SettingsScreen].
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _selectedSection = 0;

  static const _sections = <(String label, IconData icon)>[
    ('General', Icons.tune),
    ('Canvas', Icons.crop_free),
    ('Input', Icons.touch_app_outlined),
    ('Pen & Wacom', Icons.draw_outlined),
    ('Files', Icons.folder_outlined),
    ('Export', Icons.ios_share_outlined),
    ('Advanced', Icons.build_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    final settings = settingsState.settings;
    final platform = ref.watch(desktopPlatformInfoProvider);
    final shortcutState = ref.watch(shortcutControllerProvider);
    final shortcutController = ref.read(shortcutControllerProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
              return;
            }
            final activeDoc =
                ref.read(documentControllerProvider).activeDocument;
            if (activeDoc != null) {
              context.go(
                activeDoc.kind == DocumentKind.pdfNotebook
                    ? AppRoutes.pdfNotebook
                    : AppRoutes.customNotebook,
              );
            } else {
              context.go(AppRoutes.home);
            }
          },
        ),
        title: const Text('Settings'),
        actions: [
          TextButton.icon(
            onPressed: controller.resetToDefaults,
            icon: const Icon(Icons.restore, size: 18),
            label: const Text('Reset Defaults'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(
        children: [
          NavigationRail(
            extended: true,
            minExtendedWidth: 200,
            selectedIndex: _selectedSection,
            onDestinationSelected: (index) {
              setState(() => _selectedSection = index);
            },
            destinations: _sections
                .map(
                  (section) => NavigationRailDestination(
                    icon: Icon(section.$2),
                    label: Text(section.$1),
                  ),
                )
                .toList(),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (settingsState.lastError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Card(
                      color: colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(settingsState.lastError!.message),
                      ),
                    ),
                  ),
                if (_selectedSection == 0) ...[
                  const _SectionHeader(
                    title: 'General',
                    subtitle: 'Appearance, UI scaling, and local autosave.',
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          DropdownButtonFormField<AppThemePreference>(
                            initialValue: settings.themePreference,
                            decoration: const InputDecoration(
                              labelText: 'Theme',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: AppThemePreference.system,
                                child: Text('System Default'),
                              ),
                              DropdownMenuItem(
                                value: AppThemePreference.light,
                                child: Text('Light'),
                              ),
                              DropdownMenuItem(
                                value: AppThemePreference.dark,
                                child: Text('Dark'),
                              ),
                            ],
                            onChanged: (pref) {
                              if (pref != null) {
                                unawaited(controller.setThemePreference(pref));
                              }
                            },
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              const Expanded(
                                child: Text('UI Scale (HiDPI / Accessibility)'),
                              ),
                              Text('${(settings.uiScale * 100).round()}%'),
                            ],
                          ),
                          Slider(
                            min: 0.8,
                            max: 1.5,
                            divisions: 7,
                            value: settings.uiScale,
                            label: '${(settings.uiScale * 100).round()}%',
                            onChanged: controller.setUiScale,
                          ),
                          const Divider(),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Autosave Interval'),
                            subtitle: Text(
                              'Every ${settings.autosaveIntervalSeconds} seconds',
                            ),
                            trailing: DropdownButton<int>(
                              value: settings.autosaveIntervalSeconds,
                              items: const [
                                DropdownMenuItem(value: 15, child: Text('15s')),
                                DropdownMenuItem(value: 30, child: Text('30s')),
                                DropdownMenuItem(value: 60, child: Text('60s')),
                                DropdownMenuItem(
                                  value: 120,
                                  child: Text('120s'),
                                ),
                              ],
                              onChanged: (seconds) {
                                if (seconds != null) {
                                  unawaited(
                                    controller.setAutosaveIntervalSeconds(
                                      seconds,
                                    ),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else if (_selectedSection == 1) ...[
                  const _SectionHeader(
                    title: 'Canvas',
                    subtitle: 'Viewport zoom defaults and visual guides.',
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                          title: const Text('Show Page Shadows'),
                          value: settings.showPageShadows,
                          onChanged: (v) => controller.updateSettings(
                            settings.copyWith(showPageShadows: v),
                          ),
                        ),
                        SwitchListTile(
                          title: const Text('Show Rulers'),
                          value: settings.showRulers,
                          onChanged: (v) => controller.updateSettings(
                            settings.copyWith(showRulers: v),
                          ),
                        ),
                        SwitchListTile(
                          title: const Text('Show Alignment Grid'),
                          value: settings.showGrid,
                          onChanged: (v) => controller.updateSettings(
                            settings.copyWith(showGrid: v),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (_selectedSection == 2) ...[
                  const _SectionHeader(
                    title: 'Input & Palm Rejection',
                    subtitle: 'Control how stylus, mouse, and touch interact.',
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          DropdownButtonFormField<InputPolicy>(
                            initialValue: settings.inputPolicy,
                            decoration: const InputDecoration(
                              labelText: 'Input Policy',
                              border: OutlineInputBorder(),
                            ),
                            items: InputPolicy.values
                                .map(
                                  (policy) => DropdownMenuItem(
                                    value: policy,
                                    child: Text(policy.name),
                                  ),
                                )
                                .toList(),
                            onChanged: (policy) {
                              if (policy != null) {
                                unawaited(controller.setInputPolicy(policy));
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Palm Rejection'),
                            subtitle: const Text(
                              'Suppress accidental palm/finger touches while stylus is active',
                            ),
                            value: settings.palmRejectionEnabled,
                            onChanged: (v) =>
                                controller.setPalmRejection(enabled: v),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else if (_selectedSection == 3) ...[
                  const _SectionHeader(
                    title: 'Pen & Wacom Tablet',
                    subtitle:
                        'Application-scoped shortcut guidance without modifying global driver settings.',
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Detected OS Stack: ${platform.platformName}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(platform.stylusStackSummary),
                          const SizedBox(height: 12),
                          const Text(
                            'How to map Wacom pen side buttons:\n'
                            '1. Open Wacom Center / Wacom Tablet Properties.\n'
                            '2. Add InkDesk under Application-Specific Settings.\n'
                            '3. Map pen barrel buttons to InkDesk keystrokes '
                            '(e.g. E for Eraser, Space for Pan, P for Pen).',
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Registered Commands: ${shortcutState.bindings.length}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _PenButtonMappingsCard(
                    shortcutState: shortcutState,
                    controller: shortcutController,
                  ),
                  const SizedBox(height: 12),
                  _ShortcutEditorCard(
                    shortcutState: shortcutState,
                    controller: shortcutController,
                    isMacOs: platform.isMacOs,
                  ),
                  const SizedBox(height: 12),
                  const _StylusDiagnosticsCard(),
                ] else if (_selectedSection == 4) ...[
                  const _SectionHeader(
                    title: 'Files & Local Storage',
                    subtitle: 'Projects stay local under your Documents folder.',
                  ),
                  const SizedBox(height: 12),
                  const Card(
                    child: ListTile(
                      title: Text('Project Format'),
                      subtitle: Text(
                        'Folder-based ${AppConstants.projectExtension} (Schema v${AppConstants.projectSchemaVersion})',
                      ),
                    ),
                  ),
                ] else if (_selectedSection == 5) ...[
                  const _SectionHeader(
                    title: 'Export',
                    subtitle:
                        'Original PDFs remain immutable; annotations flatten only on export.',
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      title: const Text('Default Export DPI'),
                      subtitle: Text('${settings.exportDpi} DPI'),
                    ),
                  ),
                ] else ...[
                  const _SectionHeader(
                    title: 'Advanced & Diagnostics',
                    subtitle:
                        'Zero telemetry by default. Local diagnostics only.',
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                          title: const Text('Show Performance Overlay'),
                          subtitle: const Text(
                            'Displays frame timings and pointer event rate in debug/diagnostics mode',
                          ),
                          value: settings.showPerformanceOverlay,
                          onChanged: (v) =>
                              controller.setPerformanceOverlay(enabled: v),
                        ),
                        SwitchListTile(
                          title: const Text('Local Diagnostic Logging'),
                          value: settings.diagnosticLoggingEnabled,
                          onChanged: (v) => controller.updateSettings(
                            settings.copyWith(diagnosticLoggingEnabled: v),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _StylusDiagnosticsCard extends ConsumerWidget {
  const _StylusDiagnosticsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adapter = ref.watch(stylusInputAdapterProvider);
    final diagnostics = ref.watch(inputDiagnosticsProvider);
    final tracker = ref.read(inputDiagnosticsProvider.notifier);
    final theme = Theme.of(context);

    void record(PointerEvent event) {
      final sample = adapter.fromPointerEvent(event);
      tracker.recordSample(
        sample,
        adapterName: adapter.adapterName,
        supportsEnhancedTelemetry: adapter.supportsEnhancedTelemetry,
        activeStrokePoints: 0,
        wasPalmRejected: false,
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Live Stylus Diagnostics',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: record,
              onPointerMove: record,
              onPointerHover: record,
              onPointerUp: record,
              child: Container(
                height: 92,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: theme.dividerColor),
                ),
                alignment: Alignment.center,
                child: const Text(
                  'Hover or press your stylus / mouse inside this pad to inspect live telemetry',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                Text('Adapter: ${adapter.adapterName}'),
                Text('Pointer: ${diagnostics.pointerKind.name}'),
                Text(
                  'Pressure: ${diagnostics.pressure.toStringAsFixed(3)} '
                  '(${diagnostics.hasNativePressure ? "native" : "fallback"})',
                ),
                Text(
                  'Tilt: (${diagnostics.tiltX.toStringAsFixed(2)}, '
                  '${diagnostics.tiltY.toStringAsFixed(2)})',
                ),
                Text('Orientation: ${diagnostics.orientation.toStringAsFixed(2)}'),
                Text('Buttons: ${diagnostics.buttons}'),
                Text('Device ID: ${diagnostics.deviceId ?? "none"}'),
                Text('Rate: ${diagnostics.eventsPerSecond} Hz'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}


class _PenButtonMappingsCard extends StatelessWidget {
  const _PenButtonMappingsCard({
    required this.shortcutState,
    required this.controller,
  });

  final ShortcutState shortcutState;
  final ShortcutController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Direct Stylus Barrel Buttons (Hold Temporary Tool)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'When your OS/Wacom driver exposes raw stylus barrel buttons to Flutter, holding a button activates the temporary tool and releasing returns to your previous tool. Otherwise map the button in Wacom Center to the InkDesk shortcuts below.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<PenButtonAction>(
                    isExpanded: true,
                    initialValue: shortcutState.primaryBarrelAction,
                    decoration: const InputDecoration(
                      labelText: 'Primary Side Button',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: PenButtonAction.values
                        .map(
                          (a) => DropdownMenuItem(
                            value: a,
                            child: Text(a.label, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        controller.setPrimaryBarrelAction(v);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<PenButtonAction>(
                    isExpanded: true,
                    initialValue: shortcutState.secondaryBarrelAction,
                    decoration: const InputDecoration(
                      labelText: 'Secondary Side Button',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: PenButtonAction.values
                        .map(
                          (a) => DropdownMenuItem(
                            value: a,
                            child: Text(a.label, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        controller.setSecondaryBarrelAction(v);
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutEditorCard extends StatefulWidget {
  const _ShortcutEditorCard({
    required this.shortcutState,
    required this.controller,
    required this.isMacOs,
  });

  final ShortcutState shortcutState;
  final ShortcutController controller;
  final bool isMacOs;

  @override
  State<_ShortcutEditorCard> createState() => _ShortcutEditorCardState();
}

class _ShortcutEditorCardState extends State<_ShortcutEditorCard> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = _filter.trim().toLowerCase();
    final commands = AppCommandId.values.where((c) {
      if (q.isEmpty) {
        return true;
      }
      return c.label.toLowerCase().contains(q) ||
          c.category.toLowerCase().contains(q);
    }).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Keyboard Shortcuts & Wacom Mappings',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => unawaited(
                    ShortcutProfileJsonDialog.show(
                      context,
                      initialJson: widget.controller.exportProfileJson(),
                      isImport: false,
                    ),
                  ),
                  icon: const Icon(Icons.upload_outlined, size: 16),
                  label: const Text('Export JSON'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final raw = await ShortcutProfileJsonDialog.show(
                      context,
                      initialJson: '',
                      isImport: true,
                    );
                    if (raw != null && context.mounted) {
                      final res =
                          await widget.controller.importProfileJson(raw);
                      if (res.isFailure && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Invalid shortcut profile JSON.'),
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('Import JSON'),
                ),
                TextButton.icon(
                  onPressed: () =>
                      unawaited(widget.controller.resetToDefaults()),
                  icon: const Icon(Icons.restore, size: 16),
                  label: const Text('Reset Defaults'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Filter shortcuts…',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _filter = v),
            ),
            const SizedBox(height: 8),
            for (final cmd in commands)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(cmd.label),
                subtitle: Text(cmd.category),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Chip(
                      label: Text(
                        widget.shortcutState.bindings[cmd]?.formatLabel(
                              isMacOs: widget.isMacOs,
                            ) ??
                            'Unassigned',
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      onPressed: () async {
                        final updated = await ShortcutCaptureDialog.show(
                          context,
                          command: cmd,
                          currentBinding: widget.shortcutState.bindings[cmd],
                          isMacOs: widget.isMacOs,
                          onCheckConflicts: (candidate) =>
                              widget.controller.previewConflicts(
                            candidate,
                            forCommand: cmd,
                          ),
                        );
                        if (updated != null && context.mounted) {
                          final conflicts = await widget.controller
                              .setShortcut(cmd, updated);
                          if (conflicts.isNotEmpty && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Warning: Shortcut conflicts with ${conflicts.map((c) => c.label).join(', ')}',
                                ),
                              ),
                            );
                          }
                        }
                      },
                      child: const Text('Edit'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
