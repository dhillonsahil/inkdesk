import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/history/commands/annotation_commands.dart';
import 'package:inkdesk/history/commands/history_command.dart';

/// Reversible command replacing the ordered annotation list on [pageId]
/// (covers move, resize, rotate, recolor, width, z-order, grouping, and
/// multi-object transforms).
final class ReplacePageAnnotationsCommand implements HistoryCommand {
  /// Creates a [ReplacePageAnnotationsCommand].
  ReplacePageAnnotationsCommand({
    required this.description,
    required this.pageId,
    required this.beforeAnnotations,
    required this.afterAnnotations,
    required this.applyPageUpdate,
  });

  @override
  final String description;

  /// Target page ID.
  final String pageId;

  /// Snapshot before edit.
  final List<AnnotationObject> beforeAnnotations;

  /// Snapshot after edit.
  final List<AnnotationObject> afterAnnotations;

  /// Page mutator callback wired to `DocumentController`.
  final ApplyPageUpdate applyPageUpdate;

  @override
  void execute() {
    applyPageUpdate(
      pageId,
      (page) => page.copyWith(
        annotations: List<AnnotationObject>.unmodifiable(afterAnnotations),
      ),
    );
  }

  @override
  void undo() {
    applyPageUpdate(
      pageId,
      (page) => page.copyWith(
        annotations: List<AnnotationObject>.unmodifiable(beforeAnnotations),
      ),
    );
  }
}

/// Reversible command inserting duplicated or pasted annotations onto [pageId].
final class InsertAnnotationsCommand implements HistoryCommand {
  /// Creates an [InsertAnnotationsCommand].
  InsertAnnotationsCommand({
    required this.description,
    required this.pageId,
    required this.inserted,
    required this.applyPageUpdate,
  });

  @override
  final String description;

  /// Target page ID.
  final String pageId;

  /// Annotations appended onto the page.
  final List<AnnotationObject> inserted;

  /// Page mutator callback wired to `DocumentController`.
  final ApplyPageUpdate applyPageUpdate;

  @override
  void execute() {
    final ids = <String>{for (final item in inserted) item.id};
    applyPageUpdate(pageId, (page) {
      final filtered =
          page.annotations.where((a) => !ids.contains(a.id)).toList();
      return page.copyWith(
        annotations: List<AnnotationObject>.unmodifiable(
          <AnnotationObject>[...filtered, ...inserted],
        ),
      );
    });
  }

  @override
  void undo() {
    final ids = <String>{for (final item in inserted) item.id};
    applyPageUpdate(pageId, (page) {
      return page.copyWith(
        annotations: List<AnnotationObject>.unmodifiable(
          page.annotations.where((a) => !ids.contains(a.id)),
        ),
      );
    });
  }
}
