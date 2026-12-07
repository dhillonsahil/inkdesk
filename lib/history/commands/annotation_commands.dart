import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/history/commands/history_command.dart';

/// Callback used by page-scoped annotation commands to update a single page.
typedef ApplyPageUpdate = void Function(
  String pageId,
  NotebookPage Function(NotebookPage page) updater,
);

/// Command that commits a completed [StrokeAnnotation] to a page and removes
/// it cleanly on undo.
final class AddStrokeCommand implements HistoryCommand {
  /// Creates an [AddStrokeCommand].
  AddStrokeCommand({
    required this.pageId,
    required this.annotation,
    required this.applyPageUpdate,
  });

  /// Target page identifier.
  final String pageId;

  /// Committed stroke annotation.
  final StrokeAnnotation annotation;

  /// Mutator callback wired to `DocumentController`.
  final ApplyPageUpdate applyPageUpdate;

  @override
  String get description => 'Add ${annotation.stroke.toolType.name} stroke';

  @override
  void execute() {
    applyPageUpdate(pageId, (page) {
      if (page.annotations.any((a) => a.id == annotation.id)) {
        return page;
      }
      return page.copyWith(
        annotations: List<AnnotationObject>.unmodifiable(
          <AnnotationObject>[...page.annotations, annotation],
        ),
      );
    });
  }

  @override
  void undo() {
    applyPageUpdate(pageId, (page) {
      return page.copyWith(
        annotations: List<AnnotationObject>.unmodifiable(
          page.annotations.where((a) => a.id != annotation.id),
        ),
      );
    });
  }
}

/// Command that removes one or more annotations during an erase gesture,
/// restoring them at their original positions on undo.
final class RemoveAnnotationsCommand implements HistoryCommand {
  /// Creates a [RemoveAnnotationsCommand].
  RemoveAnnotationsCommand({
    required this.pageId,
    required this.removedWithIndices,
    required this.applyPageUpdate,
  });

  /// Target page identifier.
  final String pageId;

  /// Pairs of `(originalIndex, annotation)` removed during the gesture.
  final List<({int index, AnnotationObject annotation})> removedWithIndices;

  /// Mutator callback wired to `DocumentController`.
  final ApplyPageUpdate applyPageUpdate;

  @override
  String get description =>
      'Erase ${removedWithIndices.length} annotation(s)';

  @override
  void execute() {
    final removedIds = <String>{
      for (final entry in removedWithIndices) entry.annotation.id,
    };
    applyPageUpdate(pageId, (page) {
      return page.copyWith(
        annotations: List<AnnotationObject>.unmodifiable(
          page.annotations.where((a) => !removedIds.contains(a.id)),
        ),
      );
    });
  }

  @override
  void undo() {
    applyPageUpdate(pageId, (page) {
      final restored = List<AnnotationObject>.from(page.annotations);
      final sorted = List<({int index, AnnotationObject annotation})>.from(
        removedWithIndices,
      )..sort((a, b) => a.index.compareTo(b.index));

      for (final entry in sorted) {
        if (restored.any((a) => a.id == entry.annotation.id)) {
          continue;
        }
        final insertAt = entry.index.clamp(0, restored.length);
        restored.insert(insertAt, entry.annotation);
      }
      return page.copyWith(
        annotations: List<AnnotationObject>.unmodifiable(restored),
      );
    });
  }
}
