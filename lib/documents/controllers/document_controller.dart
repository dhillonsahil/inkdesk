import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Rect;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/controllers/viewport_controller.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/documents/repositories/document_repository.dart';
import 'package:inkdesk/history/commands/annotation_commands.dart';
import 'package:inkdesk/history/commands/history_command.dart';
import 'package:inkdesk/history/commands/selection_commands.dart';
import 'package:inkdesk/history/history_stack.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:inkdesk/storage/autosave_service.dart';
import 'package:path/path.dart' as p;

/// Immutable state exposed by [DocumentController].
@immutable
final class DocumentState {
  /// Creates a [DocumentState].
  const DocumentState({
    this.activeDocument,
    this.activePdfSessionId,
    this.recentDocuments = const <RecentDocumentEntry>[],
    this.pendingRecoveries = const <RecoverySnapshotEntry>[],
    this.isLoadingRecents = false,
  });

  /// Currently open PDF or Custom Notebook, if any.
  final InkDocument? activeDocument;

  /// Active PDFium session ID when [activeDocument] is a PDF Notebook.
  final String? activePdfSessionId;

  /// Cached recent projects for the Home screen.
  final List<RecentDocumentEntry> recentDocuments;

  /// Unrecovered crash-recovery autosave snapshots found on startup.
  final List<RecoverySnapshotEntry> pendingRecoveries;

  /// True while loading recents from disk.
  final bool isLoadingRecents;

  /// Returns a copy with overridden fields.
  DocumentState copyWith({
    InkDocument? activeDocument,
    bool clearActiveDocument = false,
    String? activePdfSessionId,
    bool clearPdfSession = false,
    List<RecentDocumentEntry>? recentDocuments,
    List<RecoverySnapshotEntry>? pendingRecoveries,
    bool? isLoadingRecents,
  }) {
    return DocumentState(
      activeDocument: clearActiveDocument
          ? null
          : (activeDocument ?? this.activeDocument),
      activePdfSessionId: clearPdfSession
          ? null
          : (activePdfSessionId ?? this.activePdfSessionId),
      recentDocuments: recentDocuments ?? this.recentDocuments,
      pendingRecoveries: pendingRecoveries ?? this.pendingRecoveries,
      isLoadingRecents: isLoadingRecents ?? this.isLoadingRecents,
    );
  }
}

/// Manages active [InkDocument] lifecycle, page CRUD operations with undo/redo,
/// project save/load, crash recovery, and synchronization with
/// [WorkspaceController].
final class DocumentController extends Notifier<DocumentState> {
  final HistoryStack _history = HistoryStack();

  @override
  DocumentState build() {
    unawaited(Future<void>.microtask(_initialLoad));
    return const DocumentState();
  }

  DocumentRepository get _repository => ref.read(documentRepositoryProvider);
  AutosaveRecoveryService get _autosave =>
      ref.read(autosaveRecoveryServiceProvider);
  PdfRenderService get _pdfRenderService => ref.read(pdfRenderServiceProvider);
  IdGenerator get _ids => ref.read(idGeneratorProvider);
  WorkspaceController get _workspace =>
      ref.read(workspaceControllerProvider.notifier);
  ViewportController get _viewport =>
      ref.read(viewportControllerProvider.notifier);

  Future<void> _initialLoad() async {
    if (!ref.mounted) {
      return;
    }
    await refreshRecents();
    if (!ref.mounted) {
      return;
    }
    await refreshPendingRecoveries();
  }

  /// Scans `.recovery/` for unsaved crash-recovery snapshots.
  Future<void> refreshPendingRecoveries() async {
    if (!ref.mounted) {
      return;
    }
    final recoveries = await _autosave.listPendingRecoveries();
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(pendingRecoveries: recoveries);
  }

  /// Restores an unrecovered snapshot and opens it as the active document.
  Future<Result<InkDocument>> restoreRecovery(
    RecoverySnapshotEntry entry,
  ) async {
    final result = await _autosave.restoreSnapshot(entry);
    if (!ref.mounted) {
      return result;
    }
    if (result case Success<InkDocument>(:final value)) {
      await _activateDocument(value);
      await _autosave.clearRecovery(entry.documentId);
      await refreshPendingRecoveries();
    } else if (result case Failure<InkDocument>(:final error)) {
      _workspace.reportError(
        error is AppError
            ? error
            : UnexpectedError(
                message: 'Could not restore recovery snapshot.',
                recoverySuggestion: 'Discard snapshot or open the saved project.',
                cause: error,
              ),
      );
    }
    return result;
  }

  /// Discards an unneeded crash-recovery snapshot.
  Future<void> discardRecovery(String documentId) async {
    await _autosave.clearRecovery(documentId);
    await refreshPendingRecoveries();
  }

  /// Loads recent projects from [DocumentRepository].
  Future<void> refreshRecents() async {
    if (!ref.mounted) {
      return;
    }
    state = state.copyWith(isLoadingRecents: true);
    final result = await _repository.listRecentDocuments();
    if (!ref.mounted) {
      return;
    }
    result.fold(
      onSuccess: (recents) {
        state = state.copyWith(
          recentDocuments: recents,
          isLoadingRecents: false,
        );
      },
      onFailure: (_, _) {
        state = state.copyWith(isLoadingRecents: false);
      },
    );
  }

  /// Creates and activates a new Custom Notebook.
  Future<Result<InkDocument>> createCustomNotebook({
    required String title,
    PageTemplateKind template = PageTemplateKind.ruledMedium,
    PageBackgroundPreset background = PageBackgroundPreset.offWhiteCream,
    int? customColorValue,
    double pageWidth = AppConstants.a4WidthPt,
    double pageHeight = AppConstants.a4HeightPt,
  }) async {
    final now = DateTime.now().toUtc();
    final bgColor = customColorValue ?? background.defaultArgb;
    final doc = InkDocument(
      id: _ids.nextId(),
      title: title.trim().isEmpty ? 'Untitled Notebook' : title.trim(),
      kind: DocumentKind.customNotebook,
      pages: <NotebookPage>[
        NotebookPage(
          id: _ids.nextId(),
          index: 0,
          width: pageWidth,
          height: pageHeight,
          backgroundPreset: background,
          backgroundColorValue: bgColor,
          template: template,
        ),
      ],
      createdAt: now,
      updatedAt: now,
      saveState: SaveState.unsavedChanges,
    );

    await _activateDocument(doc);
    return Success<InkDocument>(doc);
  }

  /// Opens an immutable local PDF file as a [DocumentKind.pdfNotebook].
  Future<Result<InkDocument>> openPdfFile(
    String pdfPath, {
    String? password,
  }) async {
    final result = await _repository.openPdfDocument(
      pdfPath,
      password: password,
    );
    if (result case Success<InkDocument>(:final value)) {
      await _activateDocument(value, pdfPassword: password);
    } else if (result case Failure<InkDocument>(:final error)) {
      _workspace.reportError(
        error is AppError
            ? error
            : PdfLoadError(
                message: 'Failed to open PDF file.',
                recoverySuggestion: 'Verify the PDF file is readable.',
                cause: error,
              ),
      );
    }
    return result;
  }

  /// Opens an existing `.inkdesk` project directory from disk.
  Future<Result<InkDocument>> openProject(
    String projectPath, {
    String? pdfPassword,
  }) async {
    final result = await _repository.openProject(projectPath);
    if (result case Success<InkDocument>(:final value)) {
      await _activateDocument(value, pdfPassword: pdfPassword);
      unawaited(refreshRecents());
    } else if (result case Failure<InkDocument>(:final error)) {
      _workspace.reportError(
        error is AppError
            ? error
            : UnexpectedError(
                message: 'Failed to open project.',
                recoverySuggestion:
                    'Check that the .inkdesk folder contains a valid manifest.json.',
                cause: error,
              ),
      );
    }
    return result;
  }

  /// Saves the active document atomically to its project folder.
  Future<Result<InkDocument>> saveActiveDocument() async {
    final doc = state.activeDocument;
    if (doc == null) {
      return const Failure<InkDocument>(
        UnexpectedError(
          message: 'No active document to save.',
          recoverySuggestion: 'Open or create a notebook before saving.',
        ),
      );
    }

    _workspace.setSaveState(SaveState.saving);
    final result = await _repository.saveDocument(doc);
    result.fold(
      onSuccess: (saved) {
        state = state.copyWith(activeDocument: saved);
        _workspace.setSaveState(SaveState.saved);
        unawaited(_autosave.clearRecovery(saved.id));
        unawaited(refreshRecents());
        unawaited(refreshPendingRecoveries());
      },
      onFailure: (error, _) {
        _workspace.reportError(
          error is AppError
              ? error
              : UnexpectedError(
                  message: 'Failed to save project.',
                  recoverySuggestion: 'Try Save As to choose another folder.',
                  cause: error,
                ),
        );
      },
    );
    return result;
  }

  /// Saves the active document to [destinationPath] without modifying prior copies.
  Future<Result<InkDocument>> saveActiveDocumentAs(
    String destinationPath,
  ) async {
    final doc = state.activeDocument;
    if (doc == null) {
      return const Failure<InkDocument>(
        UnexpectedError(
          message: 'No active document to save.',
          recoverySuggestion: 'Open or create a notebook before saving.',
        ),
      );
    }

    _workspace.setSaveState(SaveState.saving);
    final result = await _repository.saveDocumentAs(doc, destinationPath);
    result.fold(
      onSuccess: (saved) {
        state = state.copyWith(activeDocument: saved);
        _workspace.setSaveState(SaveState.saved);
        unawaited(_autosave.clearRecovery(saved.id));
        unawaited(refreshRecents());
        unawaited(refreshPendingRecoveries());
      },
      onFailure: (error, _) {
        _workspace.reportError(
          error is AppError
              ? error
              : UnexpectedError(
                  message: 'Failed to save project copy.',
                  recoverySuggestion: 'Verify permissions at $destinationPath.',
                  cause: error,
                ),
        );
      },
    );
    return result;
  }

  /// Inserts a new page after [afterIndex] (or at end), inheriting template &
  /// background from the reference page unless overridden.
  void insertPage({
    int? afterIndex,
    PageTemplateKind? template,
    PageBackgroundPreset? background,
  }) {
    final doc = state.activeDocument;
    if (doc == null || doc.pages.isEmpty) {
      return;
    }
    final insertAt = afterIndex == null
        ? doc.pages.length
        : (afterIndex + 1).clamp(0, doc.pages.length);
    final refPage = doc.pages[
        (afterIndex ?? (doc.pages.length - 1)).clamp(0, doc.pages.length - 1)];

    final nextBg = background ?? refPage.backgroundPreset;
    final newPage = NotebookPage(
      id: _ids.nextId(),
      index: insertAt,
      width: refPage.width,
      height: refPage.height,
      rotation: refPage.rotation,
      backgroundPreset: nextBg,
      backgroundColorValue: background != null
          ? background.defaultArgb
          : refPage.backgroundColorValue,
      template: template ?? refPage.template,
      rulingSpacing: refPage.rulingSpacing,
      margin: refPage.margin,
    );

    final beforePages = doc.pages;
    final afterPages = _reindexPages(<NotebookPage>[
      ...beforePages.sublist(0, insertAt),
      newPage,
      ...beforePages.sublist(insertAt),
    ]);

    _executePageMutation(
      description: 'Insert page ${insertAt + 1}',
      beforePages: beforePages,
      afterPages: afterPages,
      targetPageIndexAfter: insertAt,
    );
  }

  /// Duplicates the page at [index] right after itself.
  void duplicatePage(int index) {
    final doc = state.activeDocument;
    if (doc == null || index < 0 || index >= doc.pages.length) {
      return;
    }
    final source = doc.pages[index];
    final duplicate = source.copyWith(
      id: _ids.nextId(),
      index: index + 1,
    );
    final beforePages = doc.pages;
    final afterPages = _reindexPages(<NotebookPage>[
      ...beforePages.sublist(0, index + 1),
      duplicate,
      ...beforePages.sublist(index + 1),
    ]);

    _executePageMutation(
      description: 'Duplicate page ${index + 1}',
      beforePages: beforePages,
      afterPages: afterPages,
      targetPageIndexAfter: index + 1,
    );
  }

  /// Deletes the page at [index]. Refuses to delete the final remaining page.
  void deletePage(int index) {
    final doc = state.activeDocument;
    if (doc == null || index < 0 || index >= doc.pages.length) {
      return;
    }
    if (doc.pages.length <= 1) {
      _workspace.reportError(
        const UnsupportedFeatureError(
          message: 'A notebook must keep at least one page.',
          recoverySuggestion: 'Add another page before deleting this page.',
        ),
      );
      return;
    }

    final beforePages = doc.pages;
    final remaining = <NotebookPage>[
      ...beforePages.sublist(0, index),
      ...beforePages.sublist(index + 1),
    ];
    final afterPages = _reindexPages(remaining);
    final nextIndex = index.clamp(0, afterPages.length - 1);

    _executePageMutation(
      description: 'Delete page ${index + 1}',
      beforePages: beforePages,
      afterPages: afterPages,
      targetPageIndexAfter: nextIndex,
    );
  }

  /// Reorders a page from [oldIndex] to [newIndex] (Flutter ReorderableListView
  /// semantics supported via [adjustForReorderListView]).
  void reorderPage(
    int oldIndex,
    int newIndex, {
    bool adjustForReorderListView = false,
  }) {
    final doc = state.activeDocument;
    if (doc == null || oldIndex < 0 || oldIndex >= doc.pages.length) {
      return;
    }
    var targetIndex = newIndex;
    if (adjustForReorderListView && targetIndex > oldIndex) {
      targetIndex -= 1;
    }
    targetIndex = targetIndex.clamp(0, doc.pages.length - 1);
    if (oldIndex == targetIndex) {
      return;
    }

    final beforePages = doc.pages;
    final mutable = List<NotebookPage>.from(beforePages);
    final moved = mutable.removeAt(oldIndex);
    mutable.insert(targetIndex, moved);
    final afterPages = _reindexPages(mutable);

    _executePageMutation(
      description: 'Reorder page ${oldIndex + 1}',
      beforePages: beforePages,
      afterPages: afterPages,
      targetPageIndexAfter: targetIndex,
    );
  }

  /// Rotates the page at [index] by 90 degrees clockwise (or counter-clockwise).
  void rotatePage(int index, {bool clockwise = true}) {
    final doc = state.activeDocument;
    if (doc == null || index < 0 || index >= doc.pages.length) {
      return;
    }
    final page = doc.pages[index];
    const order = PageRotation.values;
    final currentPos = order.indexOf(page.rotation);
    final nextPos = clockwise
        ? (currentPos + 1) % order.length
        : (currentPos - 1 + order.length) % order.length;

    final updatedPage = page.copyWith(rotation: order[nextPos]);
    final afterPages = List<NotebookPage>.from(doc.pages)
      ..[index] = updatedPage;

    _executePageMutation(
      description: 'Rotate page ${index + 1}',
      beforePages: doc.pages,
      afterPages: afterPages,
      targetPageIndexAfter: index,
    );
  }

  /// Updates template, background preset/color, or ruling spacing for page [index].
  void updatePageAppearance(
    int index, {
    PageTemplateKind? template,
    PageBackgroundPreset? backgroundPreset,
    int? backgroundColorValue,
    double? rulingSpacing,
  }) {
    final doc = state.activeDocument;
    if (doc == null || index < 0 || index >= doc.pages.length) {
      return;
    }
    final page = doc.pages[index];
    final nextPreset = backgroundPreset ?? page.backgroundPreset;
    final nextColor = backgroundColorValue ??
        (backgroundPreset != null &&
                backgroundPreset != PageBackgroundPreset.custom
            ? backgroundPreset.defaultArgb
            : page.backgroundColorValue);

    final updated = page.copyWith(
      template: template ?? page.template,
      backgroundPreset: nextPreset,
      backgroundColorValue: nextColor,
      rulingSpacing: rulingSpacing ?? page.rulingSpacing,
    );
    final afterPages = List<NotebookPage>.from(doc.pages)..[index] = updated;

    _executePageMutation(
      description: 'Update page ${index + 1} style',
      beforePages: doc.pages,
      afterPages: afterPages,
      targetPageIndexAfter: index,
    );
  }

  /// Renames the active document.
  void renameDocument(String title) {
    final doc = state.activeDocument;
    final trimmed = title.trim();
    if (doc == null || trimmed.isEmpty || trimmed == doc.title) {
      return;
    }
    state = state.copyWith(
      activeDocument: doc.copyWith(
        title: trimmed,
        updatedAt: DateTime.now().toUtc(),
        saveState: SaveState.unsavedChanges,
      ),
    );
    _workspace
      ..setDocumentTitle(trimmed)
      ..setSaveState(SaveState.unsavedChanges);
  }

  /// Commits a completed [InkStroke] to [pageId] via an undoable command.
  void commitStroke(String pageId, InkStroke stroke) {
    final doc = state.activeDocument;
    if (doc == null) {
      return;
    }
    _history.execute(
      AddStrokeCommand(
        pageId: pageId,
        annotation: StrokeAnnotation(stroke: stroke),
        applyPageUpdate: _applyPageUpdate,
      ),
    );
    _syncHistoryFlags();
  }

  /// Removes [annotationIds] immediately during an active erase drag without
  /// pushing partial steps to history until [commitEraseBatch] completes.
  void previewEraseAnnotations(String pageId, List<String> annotationIds) {
    if (annotationIds.isEmpty) {
      return;
    }
    final idSet = annotationIds.toSet();
    _applyPageUpdate(pageId, (page) {
      return page.copyWith(
        annotations: List<AnnotationObject>.unmodifiable(
          page.annotations.where((a) => !idSet.contains(a.id)),
        ),
      );
    });
  }

  /// Records a completed erase gesture as a single undoable [HistoryCommand].
  void commitEraseBatch(
    String pageId,
    List<({int index, AnnotationObject annotation})> erasedBatch,
  ) {
    if (erasedBatch.isEmpty || state.activeDocument == null) {
      return;
    }
    _history.execute(
      RemoveAnnotationsCommand(
        pageId: pageId,
        removedWithIndices: erasedBatch,
        applyPageUpdate: _applyPageUpdate,
      ),
    );
    _syncHistoryFlags();
  }

  /// Moves [annotationIds] from [sourcePageId] onto [targetPageId] cleanly as
  /// one undoable command (`Ctrl+Z` restores them to [sourcePageId]).
  void moveAnnotationsBetweenPages({
    required String sourcePageId,
    required String targetPageId,
    required Set<String> annotationIds,
    required List<AnnotationObject> movedAnnotations,
  }) {
    final doc = state.activeDocument;
    if (doc == null ||
        annotationIds.isEmpty ||
        movedAnnotations.isEmpty ||
        sourcePageId == targetPageId) {
      return;
    }

    final srcIdx = doc.pages.indexWhere((p) => p.id == sourcePageId);
    final dstIdx = doc.pages.indexWhere((p) => p.id == targetPageId);
    if (srcIdx == -1 || dstIdx == -1) {
      return;
    }

    final beforePages = doc.pages;
    final srcPage = beforePages[srcIdx];
    final dstPage = beforePages[dstIdx];

    final nextSourceAnnotations = List<AnnotationObject>.unmodifiable(
      srcPage.annotations.where((a) => !annotationIds.contains(a.id)),
    );
    var nextZ = dstPage.annotations.isEmpty
        ? 0
        : dstPage.annotations.map((a) => a.zOrder).reduce(math.max) + 1;
    final normalizedMoved = movedAnnotations.map((obj) {
      final z = nextZ++;
      return switch (obj) {
        StrokeAnnotation(:final stroke) => StrokeAnnotation(
            stroke: stroke.copyWith(pageId: targetPageId, zOrder: z),
          ),
        TextAnnotation() => obj.copyWith(pageId: targetPageId, zOrder: z),
        ShapeAnnotation() => obj.copyWith(pageId: targetPageId, zOrder: z),
        ImageAnnotation() => obj.copyWith(pageId: targetPageId, zOrder: z),
      };
    }).toList();
    final nextTargetAnnotations = List<AnnotationObject>.unmodifiable(
      <AnnotationObject>[...dstPage.annotations, ...normalizedMoved],
    );

    final afterPages = List<NotebookPage>.unmodifiable(<NotebookPage>[
      for (final p in beforePages)
        if (p.id == sourcePageId)
          p.copyWith(annotations: nextSourceAnnotations)
        else if (p.id == targetPageId)
          p.copyWith(annotations: nextTargetAnnotations)
        else
          p,
    ]);

    _executePageMutation(
      description: 'Move annotations to page ${dstIdx + 1}',
      beforePages: beforePages,
      afterPages: afterPages,
      targetPageIndexAfter: dstIdx,
    );
  }

  /// Replaces the annotation list on [pageId] as a single undoable command.
  void replacePageAnnotations({
    required String description,
    required String pageId,
    required List<AnnotationObject> beforeAnnotations,
    required List<AnnotationObject> afterAnnotations,
  }) {
    if (state.activeDocument == null) {
      return;
    }
    _history.execute(
      ReplacePageAnnotationsCommand(
        description: description,
        pageId: pageId,
        beforeAnnotations: beforeAnnotations,
        afterAnnotations: afterAnnotations,
        applyPageUpdate: _applyPageUpdate,
      ),
    );
    _syncHistoryFlags();
  }

  /// Inserts duplicated or pasted [annotations] onto [pageId] via undoable command.
  void insertAnnotations({
    required String description,
    required String pageId,
    required List<AnnotationObject> annotations,
  }) {
    if (annotations.isEmpty || state.activeDocument == null) {
      return;
    }
    _history.execute(
      InsertAnnotationsCommand(
        description: description,
        pageId: pageId,
        inserted: annotations,
        applyPageUpdate: _applyPageUpdate,
      ),
    );
    _syncHistoryFlags();
  }

  /// Deletes annotations matching [ids] on [pageId] via undoable command.
  void deleteAnnotationsByIds(String pageId, Set<String> ids) {
    final doc = state.activeDocument;
    if (doc == null || ids.isEmpty) {
      return;
    }
    final page = doc.pages.where((p) => p.id == pageId).firstOrNull;
    if (page == null) {
      return;
    }
    final batch = <({int index, AnnotationObject annotation})>[];
    for (var i = 0; i < page.annotations.length; i++) {
      final obj = page.annotations[i];
      if (ids.contains(obj.id)) {
        batch.add((index: i, annotation: obj));
      }
    }
    if (batch.isEmpty) {
      return;
    }
    _history.execute(
      RemoveAnnotationsCommand(
        pageId: pageId,
        removedWithIndices: batch,
        applyPageUpdate: _applyPageUpdate,
      ),
    );
    _syncHistoryFlags();
  }

  /// Inserts a validated local image file onto [pageId] via undoable command.
  Future<Result<ImageAnnotation>> insertImageFromFile({
    required String pageId,
    required String filePath,
  }) async {
    final ext = p.extension(filePath).toLowerCase();
    const allowed = <String>{'.png', '.jpg', '.jpeg', '.webp', '.gif'};
    if (!allowed.contains(ext)) {
      return Failure<ImageAnnotation>(
        UnsupportedFeatureError(
          message: 'Unsupported image format "$ext".',
          recoverySuggestion: 'Use PNG, JPG, JPEG, WebP, or GIF.',
        ),
      );
    }

    final bytesResult = await ref.read(fileSystemServiceProvider).readBytes(
          filePath,
        );
    if (bytesResult case Failure<Uint8List>(:final error, :final stackTrace)) {
      return Failure<ImageAnnotation>(error, stackTrace: stackTrace);
    }

    return insertImageFromBytes(
      pageId: pageId,
      bytes: (bytesResult as Success<Uint8List>).value,
      extension: ext,
    );
  }

  /// Inserts raw image [bytes] onto [pageId] centered on the page.
  Future<Result<ImageAnnotation>> insertImageFromBytes({
    required String pageId,
    required Uint8List bytes,
    String extension = '.png',
  }) async {
    final doc = state.activeDocument;
    if (doc == null) {
      return const Failure<ImageAnnotation>(
        UnexpectedError(
          message: 'No active document.',
          recoverySuggestion: 'Open a notebook before inserting an image.',
        ),
      );
    }
    final page = doc.pages.where((pg) => pg.id == pageId).firstOrNull;
    if (page == null) {
      return const Failure<ImageAnnotation>(
        UnexpectedError(
          message: 'Target page not found.',
          recoverySuggestion: 'Select a valid page.',
        ),
      );
    }

    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final naturalW = frame.image.width;
      final naturalH = frame.image.height;
      frame.image.dispose();
      codec.dispose();

      final maxW = page.width * 0.65;
      final maxH = page.height * 0.65;
      final scale = math.min<double>(
        1,
        math.min(maxW / math.max(1, naturalW), maxH / math.max(1, naturalH)),
      );
      final displayW = math.max<double>(48, naturalW * scale);
      final displayH = math.max<double>(48, naturalH * scale);
      final left = (page.width - displayW) * 0.5;
      final top = (page.height - displayH) * 0.5;

      final imageId = _ids.nextId();
      final relPath = p.join('assets', '$imageId$extension');
      ref.read(stagedImageAssetsProvider).put(relPath, bytes);

      final nextZ = page.annotations.isEmpty
          ? 0
          : page.annotations.map((a) => a.zOrder).reduce(math.max) + 1;
      final now = DateTime.now().toUtc();

      final annotation = ImageAnnotation(
        id: imageId,
        pageId: page.id,
        zOrder: nextZ,
        bounds: Rect.fromLTWH(left, top, displayW, displayH),
        opacity: 1,
        createdAt: now,
        updatedAt: now,
        assetRelativePath: relPath,
        naturalWidth: naturalW,
        naturalHeight: naturalH,
      );

      insertAnnotations(
        description: 'Insert image',
        pageId: page.id,
        annotations: <AnnotationObject>[annotation],
      );
      return Success<ImageAnnotation>(annotation);
    } on Exception catch (e, st) {
      return Failure<ImageAnnotation>(
        UnsupportedFeatureError(
          message: 'Unable to decode the selected image.',
          recoverySuggestion: 'Ensure the file is a valid PNG, JPG, WebP, or GIF.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  void _applyPageUpdate(
    String pageId,
    NotebookPage Function(NotebookPage page) updater,
  ) {
    final doc = state.activeDocument;
    if (doc == null) {
      return;
    }
    var changed = false;
    final nextPages = <NotebookPage>[
      for (final page in doc.pages)
        if (page.id == pageId)
          () {
            changed = true;
            return updater(page);
          }()
        else
          page,
    ];
    if (!changed) {
      return;
    }
    state = state.copyWith(
      activeDocument: doc.copyWith(
        pages: nextPages,
        updatedAt: DateTime.now().toUtc(),
        saveState: SaveState.unsavedChanges,
      ),
    );
    _workspace.setSaveState(SaveState.unsavedChanges);
  }

  /// Undoes the last document command.
  void undo() {
    if (_history.undo()) {
      _syncHistoryFlags();
    }
  }

  /// Redoes the last undone document command.
  void redo() {
    if (_history.redo()) {
      _syncHistoryFlags();
    }
  }

  /// Toggles a bookmark on [pageIndex] (adding if absent, removing if present).
  void toggleBookmarkOnPage(int pageIndex, {String? label}) {
    final doc = state.activeDocument;
    if (doc == null || pageIndex < 0 || pageIndex >= doc.pages.length) {
      return;
    }
    final existing = doc.bookmarks.where((b) => b.pageIndex == pageIndex).toList();
    final List<DocumentBookmark> next;
    if (existing.isNotEmpty) {
      next = doc.bookmarks.where((b) => b.pageIndex != pageIndex).toList();
    } else {
      next = <DocumentBookmark>[
        ...doc.bookmarks,
        DocumentBookmark(
          id: _ids.nextId(),
          pageIndex: pageIndex,
          label: label?.trim().isNotEmpty ?? false
              ? label!.trim()
              : 'Page ${pageIndex + 1}',
          createdAt: DateTime.now().toUtc(),
        ),
      ]..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));
    }
    final updated = doc.copyWith(
      bookmarks: List<DocumentBookmark>.unmodifiable(next),
      updatedAt: DateTime.now().toUtc(),
      saveState: SaveState.unsavedChanges,
    );
    state = state.copyWith(activeDocument: updated);
    _workspace.setSaveState(SaveState.unsavedChanges);
    _syncHistoryFlags();
  }

  /// Renames an existing bookmark [bookmarkId].
  void renameBookmark(String bookmarkId, String label) {
    final doc = state.activeDocument;
    final trimmed = label.trim();
    if (doc == null || trimmed.isEmpty) {
      return;
    }
    final updated = doc.copyWith(
      bookmarks: List<DocumentBookmark>.unmodifiable(
        doc.bookmarks.map(
          (b) => b.id == bookmarkId ? b.copyWith(label: trimmed) : b,
        ),
      ),
      updatedAt: DateTime.now().toUtc(),
      saveState: SaveState.unsavedChanges,
    );
    state = state.copyWith(activeDocument: updated);
    _workspace.setSaveState(SaveState.unsavedChanges);
    _syncHistoryFlags();
  }

  /// Removes a bookmark [bookmarkId].
  void removeBookmark(String bookmarkId) {
    final doc = state.activeDocument;
    if (doc == null) {
      return;
    }
    final updated = doc.copyWith(
      bookmarks: List<DocumentBookmark>.unmodifiable(
        doc.bookmarks.where((b) => b.id != bookmarkId),
      ),
      updatedAt: DateTime.now().toUtc(),
      saveState: SaveState.unsavedChanges,
    );
    state = state.copyWith(activeDocument: updated);
    _workspace.setSaveState(SaveState.unsavedChanges);
    _syncHistoryFlags();
  }

  Future<void> _activateDocument(
    InkDocument doc, {
    String? pdfPassword,
  }) async {
    final previousSession = state.activePdfSessionId;
    if (previousSession != null) {
      unawaited(_pdfRenderService.closeDocument(previousSession));
    }

    String? nextPdfSessionId;
    if (doc.kind == DocumentKind.pdfNotebook && doc.sourcePdfPath != null) {
      final opened = await _pdfRenderService.openFile(
        doc.sourcePdfPath!,
        password: pdfPassword,
      );
      opened.fold(
        onSuccess: (info) => nextPdfSessionId = info.documentId,
        onFailure: (error, _) {
          _workspace.reportError(
            error is AppError
                ? error
                : PdfLoadError(
                    message: 'Source PDF could not be loaded.',
                    recoverySuggestion:
                        'Check if the original PDF file was moved or encrypted.',
                    cause: error,
                  ),
          );
        },
      );
    }

    _history.clear();
    state = state.copyWith(
      activeDocument: doc,
      activePdfSessionId: nextPdfSessionId,
      clearPdfSession: nextPdfSessionId == null,
    );
    _workspace
      ..setDocumentContext(
        title: doc.title,
        kind: doc.kind,
        totalPages: doc.pageCount,
      )
      ..setSaveState(doc.saveState);
    _syncHistoryFlags();
    _viewport.resetForNewDocument(doc.pages);
  }

  void _executePageMutation({
    required String description,
    required List<NotebookPage> beforePages,
    required List<NotebookPage> afterPages,
    required int targetPageIndexAfter,
  }) {
    final doc = state.activeDocument;
    if (doc == null) {
      return;
    }
    _history.execute(
      _ReplacePagesCommand(
        description: description,
        beforePages: beforePages,
        afterPages: afterPages,
        applyPages: (pages, focusIndex) {
          final current = state.activeDocument;
          if (current == null) {
            return;
          }
          final updated = current.copyWith(
            pages: pages,
            updatedAt: DateTime.now().toUtc(),
            saveState: SaveState.unsavedChanges,
          );
          state = state.copyWith(activeDocument: updated);
          _workspace
            ..setTotalPages(updated.pageCount)
            ..setCurrentPageIndex(focusIndex)
            ..setSaveState(SaveState.unsavedChanges);
        },
        focusIndexOnExecute: targetPageIndexAfter,
        focusIndexOnUndo:
            ref.read(workspaceControllerProvider).currentPageIndex.clamp(
                  0,
                  beforePages.length - 1,
                ),
      ),
    );
    _syncHistoryFlags();
  }

  void _syncHistoryFlags() {
    _workspace.setHistoryAvailability(
      canUndo: _history.canUndo,
      canRedo: _history.canRedo,
    );
    final doc = state.activeDocument;
    if (doc != null && doc.saveState == SaveState.unsavedChanges) {
      final interval =
          ref.read(settingsControllerProvider).settings.autosaveIntervalSeconds;
      _autosave.scheduleSnapshot(doc, intervalSeconds: interval);
    }
  }

  static List<NotebookPage> _reindexPages(List<NotebookPage> pages) {
    return <NotebookPage>[
      for (var i = 0; i < pages.length; i++) pages[i].copyWith(index: i),
    ];
  }
}

final class _ReplacePagesCommand implements HistoryCommand {
  _ReplacePagesCommand({
    required this.description,
    required this.beforePages,
    required this.afterPages,
    required this.applyPages,
    required this.focusIndexOnExecute,
    required this.focusIndexOnUndo,
  });

  @override
  final String description;

  final List<NotebookPage> beforePages;
  final List<NotebookPage> afterPages;
  final void Function(List<NotebookPage> pages, int focusIndex) applyPages;
  final int focusIndexOnExecute;
  final int focusIndexOnUndo;

  @override
  void execute() => applyPages(afterPages, focusIndexOnExecute);

  @override
  void undo() => applyPages(beforePages, focusIndexOnUndo);
}

/// Riverpod provider for [DocumentController].
final documentControllerProvider =
    NotifierProvider<DocumentController, DocumentState>(DocumentController.new);
