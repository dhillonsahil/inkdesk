import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/selection/annotation_transform.dart';
import 'package:inkdesk/annotations/selection/selection_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Renders selection bounding boxes, 8 resize handles, the top rotation
/// handle, and active rectangular marquee / freehand lasso overlays.
final class SelectionOverlayPainter extends CustomPainter {
  /// Creates a [SelectionOverlayPainter].
  const SelectionOverlayPainter({
    required this.pageId,
    required this.annotations,
    required this.selectionState,
    this.zoom = 1,
  });

  /// Page identifier for this overlay.
  final String pageId;

  /// Committed annotations on the page.
  final List<AnnotationObject> annotations;

  /// Current selection state.
  final SelectionState selectionState;

  /// Viewport zoom used to keep handles constant screen size.
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    if (selectionState.selectedPageId != pageId) {
      return;
    }

    final invScale = (1 / zoom).clamp(0.2, 2.5);

    // Paint active marquee or lasso.
    if (selectionState.marqueeRect != null) {
      final rect = selectionState.marqueeRect!;
      canvas
        ..drawRect(
          rect,
          Paint()
            ..color = const Color(0x1E2563EB)
            ..style = PaintingStyle.fill,
        )
        ..drawRect(
          rect,
          Paint()
            ..color = const Color(0xFF2563EB)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.25 * invScale,
        );
    } else if (selectionState.lassoPoints.length >= 2) {
      final path = Path()
        ..moveTo(
          selectionState.lassoPoints.first.dx,
          selectionState.lassoPoints.first.dy,
        );
      for (var i = 1; i < selectionState.lassoPoints.length; i++) {
        path.lineTo(
          selectionState.lassoPoints[i].dx,
          selectionState.lassoPoints[i].dy,
        );
      }
      if (selectionState.lassoPoints.length >= 3) {
        path.close();
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0x1E2563EB)
            ..style = PaintingStyle.fill,
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF2563EB)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3 * invScale,
      );
    }

    if (!selectionState.hasSelection) {
      return;
    }

    final selected = annotations
        .where((a) => selectionState.selectedIds.contains(a.id))
        .toList();
    if (selected.isEmpty) {
      return;
    }

    final box = selectionState.previewBounds ??
        AnnotationTransformMath.computeSelectionBounds(selected);

    canvas.save();
    if (selectionState.previewRotationRadians.abs() > 1e-4) {
      canvas
        ..translate(box.center.dx, box.center.dy)
        ..rotate(selectionState.previewRotationRadians)
        ..translate(-box.center.dx, -box.center.dy);
    }

    // Bounding outline.
    canvas.drawRect(
      box,
      Paint()
        ..color = const Color(0xFF2563EB)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * invScale,
    );

    // Rotation stem + circle handle.
    final rotCenter = Offset(box.center.dx, box.top - 22 * invScale);
    canvas
      ..drawLine(
        box.topCenter,
        rotCenter,
        Paint()
          ..color = const Color(0xFF2563EB)
          ..strokeWidth = 1.2 * invScale,
      )
      ..drawCircle(
        rotCenter,
        5 * invScale,
        Paint()..color = Colors.white,
      )
      ..drawCircle(
        rotCenter,
        5 * invScale,
        Paint()
          ..color = const Color(0xFF2563EB)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * invScale,
      );

    // 8 resize handles.
    final handleSize = 7 * invScale;
    final fillPaint = Paint()..color = Colors.white;
    final borderPaint = Paint()
      ..color = const Color(0xFF2563EB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4 * invScale;

    for (final pt in <Offset>[
      box.topLeft,
      box.topCenter,
      box.topRight,
      box.centerLeft,
      box.centerRight,
      box.bottomLeft,
      box.bottomCenter,
      box.bottomRight,
    ]) {
      final handleRect = Rect.fromCenter(
        center: pt,
        width: handleSize,
        height: handleSize,
      );
      canvas
        ..drawRect(handleRect, fillPaint)
        ..drawRect(handleRect, borderPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SelectionOverlayPainter oldDelegate) {
    return oldDelegate.pageId != pageId ||
        oldDelegate.selectionState != selectionState ||
        oldDelegate.zoom != zoom ||
        !identical(oldDelegate.annotations, annotations);
  }
}
