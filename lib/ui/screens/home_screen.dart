import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/app/router.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ui/dialogs/new_notebook_dialog.dart';
import 'package:inkdesk/ui/dialogs/wacom_onboarding_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Landing hub for opening PDFs, creating custom notebooks, opening `.inkdesk`
/// projects, viewing recent local projects, and accessing settings.
class HomeScreen extends ConsumerWidget {
  /// Creates a [HomeScreen].
  const HomeScreen({super.key});

  Future<void> _createCustomNotebook(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final config = await NewNotebookDialog.show(context);
    if (config == null || !context.mounted) {
      return;
    }
    await ref.read(documentControllerProvider.notifier).createCustomNotebook(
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

  Future<void> _openPdfNotebook(BuildContext context, WidgetRef ref) async {
    final picker = ref.read(filePickerServiceProvider);
    final pdfPath = await picker.pickPdfFile();
    if (pdfPath == null || !context.mounted) {
      return;
    }

    final docController = ref.read(documentControllerProvider.notifier);
    var result = await docController.openPdfFile(pdfPath);

    if (result case Failure<InkDocument>(error: final err)
        when err is PdfLoadError && err.isPasswordProtected && context.mounted) {
      final password = await showDialog<String>(
        context: context,
        builder: (_) => const _PdfPasswordDialog(),
      );
      if (password != null && context.mounted) {
        result = await docController.openPdfFile(pdfPath, password: password);
      }
    }

    if (!context.mounted) {
      return;
    }

    result.fold(
      onSuccess: (_) => context.go(AppRoutes.pdfNotebook),
      onFailure: (error, _) {
        final message = error is AppError
            ? '${error.message} ${error.recoverySuggestion}'
            : error.toString();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      },
    );
  }

  Future<void> _openExistingProject(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final picker = ref.read(filePickerServiceProvider);
    final selectedDir = await picker.pickOpenProjectDirectory();
    if (selectedDir == null || !context.mounted) {
      return;
    }
    final result = await ref
        .read(documentControllerProvider.notifier)
        .openProject(selectedDir);
    if (!context.mounted) {
      return;
    }
    result.fold(
      onSuccess: (doc) {
        context.go(
          doc.kind == DocumentKind.pdfNotebook
              ? AppRoutes.pdfNotebook
              : AppRoutes.customNotebook,
        );
      },
      onFailure: (error, _) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final platform = ref.watch(desktopPlatformInfoProvider);
    final docState = ref.watch(documentControllerProvider);
    final docController = ref.read(documentControllerProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: Column(
        children: [
          Container(
            height: AppConstants.headerBarHeight + 8,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              border: Border(
                bottom: BorderSide(color: theme.dividerColor),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.draw_rounded,
                  color: colorScheme.primary,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Text(
                  AppConstants.appName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'v${AppConstants.appVersion} • Local-First',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => unawaited(WacomOnboardingDialog.show(context)),
                  icon: const Icon(Icons.draw_outlined, size: 18),
                  label: const Text('Wacom Setup'),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => _openExistingProject(context, ref),
                  icon: const Icon(Icons.folder_open_outlined, size: 18),
                  label: const Text('Open Project'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => unawaited(context.push(AppRoutes.settings)),
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: const Text('Settings'),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 980),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Workspace',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Annotate immutable PDFs and write in structured vector notebooks offline.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 22),
                      if (docState.pendingRecoveries.isNotEmpty) ...[
                        for (final recovery in docState.pendingRecoveries)
                          Card(
                            color: colorScheme.tertiaryContainer
                                .withValues(alpha: 0.45),
                            child: ListTile(
                              leading: Icon(
                                Icons.restore_page_outlined,
                                color: colorScheme.tertiary,
                              ),
                              title: Text(
                                'Recover Unsaved Session: ${recovery.title}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${recovery.pageCount} page(s) • Autosaved ${recovery.savedAt.toLocal().toString().split('.').first}',
                              ),
                              trailing: Wrap(
                                spacing: 8,
                                children: [
                                  TextButton(
                                    onPressed: () => unawaited(
                                      docController.discardRecovery(
                                        recovery.documentId,
                                      ),
                                    ),
                                    child: const Text('Discard'),
                                  ),
                                  FilledButton(
                                    onPressed: () async {
                                      final res = await docController
                                          .restoreRecovery(recovery);
                                      if (!context.mounted) {
                                        return;
                                      }
                                      res.fold(
                                        onSuccess: (restored) {
                                          context.go(
                                            restored.kind ==
                                                    DocumentKind.pdfNotebook
                                                ? AppRoutes.pdfNotebook
                                                : AppRoutes.customNotebook,
                                          );
                                        },
                                        onFailure: (error, _) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(error.toString()),
                                            ),
                                          );
                                        },
                                      );
                                    },
                                    child: const Text('Recover'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),
                      ],
                      if (docState.activeDocument != null) ...[
                        Card(
                          color: colorScheme.primaryContainer
                              .withValues(alpha: 0.35),
                          child: ListTile(
                            leading: Icon(
                              Icons.edit_document,
                              color: colorScheme.primary,
                            ),
                            title: Text(
                              'Resume: ${docState.activeDocument!.title}',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${docState.activeDocument!.pageCount} page(s) currently open in workspace',
                            ),
                            trailing: FilledButton(
                              onPressed: () {
                                final active = docState.activeDocument!;
                                context.go(
                                  active.kind == DocumentKind.pdfNotebook
                                      ? AppRoutes.pdfNotebook
                                      : AppRoutes.customNotebook,
                                );
                              },
                              child: const Text('Resume'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 640;
                          final cards = [
                            _ActionCard(
                              icon: Icons.picture_as_pdf_outlined,
                              title: 'PDF Annotation Workspace',
                              subtitle:
                                  'Open a PDF as an immutable background with vector ink layers.',
                              buttonLabel: 'Open PDF File',
                              isPrimary: true,
                              onPressed: () =>
                                  unawaited(_openPdfNotebook(context, ref)),
                            ),
                            _ActionCard(
                              icon: Icons.note_add_outlined,
                              title: 'Custom Notebook',
                              subtitle:
                                  'Blank, ruled, graph, or dot-grid pages stored locally in .inkdesk.',
                              buttonLabel: 'New Custom Notebook',
                              isPrimary: false,
                              onPressed: () =>
                                  _createCustomNotebook(context, ref),
                            ),
                          ];
                          if (wide) {
                            return Row(
                              children: [
                                Expanded(child: cards[0]),
                                const SizedBox(width: 16),
                                Expanded(child: cards[1]),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              cards[0],
                              const SizedBox(height: 12),
                              cards[1],
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 28),
                      Row(
                        children: [
                          Text(
                            'Recent Documents',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Refresh Recents',
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: docController.refreshRecents,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (docState.recentDocuments.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.folder_open_outlined,
                                  size: 32,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'No recent projects yet',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Create and save a Custom Notebook (.inkdesk) to see it listed here for quick reopening.',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Card(
                          child: Column(
                            children: [
                              for (final entry in docState.recentDocuments)
                                ListTile(
                                  leading: Icon(
                                    entry.kind == DocumentKind.pdfNotebook
                                        ? Icons.picture_as_pdf_outlined
                                        : Icons.book_outlined,
                                    color: colorScheme.primary,
                                  ),
                                  title: Text(entry.title),
                                  subtitle: Text(
                                    '${entry.pageCount} page(s) • ${entry.path}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Remove from Recents',
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      unawaited(
                                        ref
                                            .read(documentRepositoryProvider)
                                            .removeRecentDocument(entry.id)
                                            .then(
                                              (_) => docController
                                                  .refreshRecents(),
                                            ),
                                      );
                                    },
                                  ),
                                  onTap: () async {
                                    final opened = await docController
                                        .openProject(entry.path);
                                    if (!context.mounted) {
                                      return;
                                    }
                                    opened.fold(
                                      onSuccess: (doc) => context.go(
                                        doc.kind == DocumentKind.pdfNotebook
                                            ? AppRoutes.pdfNotebook
                                            : AppRoutes.customNotebook,
                                      ),
                                      onFailure: (error, _) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(error.toString()),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 20),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Icon(
                                Icons.draw_outlined,
                                size: 28,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Wacom & Stylus Ready (${platform.platformName})',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      platform.stylusStackSummary,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              TextButton(
                                onPressed: () =>
                                    unawaited(context.push(AppRoutes.settings)),
                                child: const Text('Configure'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.isPrimary,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final bool isPrimary;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 28, color: colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            if (isPrimary)
              FilledButton(
                onPressed: onPressed,
                child: Text(buttonLabel),
              )
            else
              OutlinedButton(
                onPressed: onPressed,
                child: Text(buttonLabel),
              ),
          ],
        ),
      ),
    );
  }
}


class _PdfPasswordDialog extends StatefulWidget {
  const _PdfPasswordDialog();

  @override
  State<_PdfPasswordDialog> createState() => _PdfPasswordDialogState();
}

class _PdfPasswordDialogState extends State<_PdfPasswordDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Password-Protected PDF'),
      content: TextField(
        controller: _controller,
        obscureText: true,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'PDF Password',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Unlock'),
        ),
      ],
    );
  }
}
