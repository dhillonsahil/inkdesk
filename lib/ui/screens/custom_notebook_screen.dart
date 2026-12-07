import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/canvas/views/interactive_canvas_viewport.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ui/shell/workspace_shell.dart';
import 'package:material_ui/material_ui.dart';

/// Workspace view for Custom Notebooks (blank, ruled, graph, dot-grid, Cornell).
///
/// Hosts [InteractiveCanvasViewport] inside [WorkspaceShell] and ensures a
/// fallback custom notebook exists if navigated directly to `/notebook`.
class CustomNotebookScreen extends ConsumerStatefulWidget {
  /// Creates a [CustomNotebookScreen].
  const CustomNotebookScreen({super.key});

  @override
  ConsumerState<CustomNotebookScreen> createState() =>
      _CustomNotebookScreenState();
}

class _CustomNotebookScreenState extends ConsumerState<CustomNotebookScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final docState = ref.read(documentControllerProvider);
      if (docState.activeDocument == null ||
          docState.activeDocument!.kind != DocumentKind.customNotebook) {
        unawaited(
          ref.read(documentControllerProvider.notifier).createCustomNotebook(
                title: 'Untitled Notebook',
              ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeDoc = ref.watch(documentControllerProvider).activeDocument;
    final pages = activeDoc?.pages ?? const <NotebookPage>[];

    return WorkspaceShell(
      canvasBody: pages.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : InteractiveCanvasViewport(pages: pages),
    );
  }
}
