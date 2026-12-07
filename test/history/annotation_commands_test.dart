import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/history/commands/annotation_commands.dart';
import 'package:inkdesk/history/history_stack.dart';
import 'package:inkdesk/ink/models/ink_models.dart';

StrokeAnnotation _makeStroke(String id, int zOrder) {
  final now = DateTime.utc(2026);
  const pt = InkPoint(
    x: 10,
    y: 10,
    pressure: 0.5,
    timestampMicros: 1,
    pointerKind: PointerKind.stylus,
  );
  return StrokeAnnotation(
    stroke: InkStroke(
      id: id,
      pageId: 'page-1',
      toolType: InkToolKind.pen,
      colorValue: 0xFF000000,
      baseWidth: 2,
      opacity: 1,
      zOrder: zOrder,
      createdAt: now,
      updatedAt: now,
      rawPoints: const <InkPoint>[pt],
      smoothedPoints: const <InkPoint>[pt],
      bounds: const Rect.fromLTWH(8, 8, 4, 4),
    ),
  );
}

void main() {
  group('Annotation History Commands', () {
    test('AddStrokeCommand and RemoveAnnotationsCommand undo/redo cleanly', () {
      var page = const NotebookPage(id: 'page-1', index: 0);
      final stack = HistoryStack();

      void applyUpdate(
        String pageId,
        NotebookPage Function(NotebookPage) updater,
      ) {
        if (page.id == pageId) {
          page = updater(page);
        }
      }

      final s1 = _makeStroke('s1', 0);
      final s2 = _makeStroke('s2', 1);
      final s3 = _makeStroke('s3', 2);

      stack
        ..execute(
          AddStrokeCommand(
            pageId: 'page-1',
            annotation: s1,
            applyPageUpdate: applyUpdate,
          ),
        )
        ..execute(
          AddStrokeCommand(
            pageId: 'page-1',
            annotation: s2,
            applyPageUpdate: applyUpdate,
          ),
        )
        ..execute(
          AddStrokeCommand(
            pageId: 'page-1',
            annotation: s3,
            applyPageUpdate: applyUpdate,
          ),
        );

      expect(page.annotations.map((a) => a.id), <String>['s1', 's2', 's3']);

      // Erase s1 (index 0) and s3 (index 2) in one gesture.
      stack.execute(
        RemoveAnnotationsCommand(
          pageId: 'page-1',
          removedWithIndices: <({int index, AnnotationObject annotation})>[
            (index: 0, annotation: s1),
            (index: 2, annotation: s3),
          ],
          applyPageUpdate: applyUpdate,
        ),
      );
      expect(page.annotations.map((a) => a.id), <String>['s2']);

      // Undo restores both at original positions.
      stack.undo();
      expect(page.annotations.map((a) => a.id), <String>['s1', 's2', 's3']);

      // Undo adding s3.
      stack.undo();
      expect(page.annotations.map((a) => a.id), <String>['s1', 's2']);

      // Redo adding s3 and erasing s1+s3.
      stack
        ..redo()
        ..redo();
      expect(page.annotations.map((a) => a.id), <String>['s2']);
    });
  });
}
