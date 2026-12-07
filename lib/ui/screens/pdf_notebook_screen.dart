import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/controllers/viewport_controller.dart';
import 'package:inkdesk/canvas/views/interactive_canvas_viewport.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/pdf/viewer/pdf_page_background.dart';
import 'package:inkdesk/ui/shell/workspace_shell.dart';
import 'package:material_ui/material_ui.dart';

/// Workspace view for PDF-backed annotation notebooks.
///
/// Renders immutable source PDF pages via [PdfPageBackgroundWidget] underneath
/// the vector ink & annotation overlay in [InteractiveCanvasViewport].
class PdfNotebookScreen extends ConsumerWidget {
  /// Creates a [PdfNotebookScreen].
  const PdfNotebookScreen({super.key});

  Future<void> _pickAndOpenPdf(BuildContext context, WidgetRef ref) async {
    final picker = ref.read(filePickerServiceProvider);
    final path = await picker.pickPdfFile();
    if (path == null || !context.mounted) {
      return;
    }

    final docController = ref.read(documentControllerProvider.notifier);
    var result = await docController.openPdfFile(path);

    if (result case Failure<InkDocument>(error: final err)
        when err is PdfLoadError && err.isPasswordProtected && context.mounted) {
      final password = await _askPassword(context);
      if (password != null && context.mounted) {
        result = await docController.openPdfFile(path, password: password);
      }
    }
  }

  Future<String?> _askPassword(BuildContext context) {
    return showDialog<String>(
      context: context,
      builder: (_) => const _PdfUnlockDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docState = ref.watch(documentControllerProvider);
    final zoom = ref.watch(viewportControllerProvider).zoom;
    final activeDoc = docState.activeDocument;
    final pdfSessionId = docState.activePdfSessionId;
    final hasPdf =
        activeDoc != null && activeDoc.kind == DocumentKind.pdfNotebook;

    return WorkspaceShell(
      canvasBody: !hasPdf
          ? Center(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.picture_as_pdf_outlined, size: 48),
                      const SizedBox(height: 12),
                      const Text(
                        'Open a Local PDF to Annotate',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Your original PDF remains immutable; ink layers are stored separately.',
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: () =>
                            unawaited(_pickAndOpenPdf(context, ref)),
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Choose PDF File'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : InteractiveCanvasViewport(
              pages: activeDoc.pages,
              pageOverlayBuilder: pdfSessionId == null
                  ? null
                  : (context, page) => PdfPageBackgroundWidget(
                        pdfSessionId: pdfSessionId,
                        page: page,
                        zoom: zoom,
                      ),
            ),
    );
  }
}

class _PdfUnlockDialog extends StatefulWidget {
  const _PdfUnlockDialog();

  @override
  State<_PdfUnlockDialog> createState() => _PdfUnlockDialogState();
}

class _PdfUnlockDialogState extends State<_PdfUnlockDialog> {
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
