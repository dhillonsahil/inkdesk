import 'dart:math' as math;

import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/rendering/object_annotation_renderer.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/rendering/ink_stroke_renderer.dart';
import 'package:inkdesk/ink/smoothing/ink_geometry.dart';
import 'package:material_ui/material_ui.dart';

/// Mutable low-latency buffer backing the live active-stroke and hover-cursor
/// overlay layer.
///
/// Extends [ChangeNotifier] so pointer-move and hover updates trigger ONLY
/// [ActiveStrokeOverlayPainter] inside its dedicated `RepaintBoundary`,
/// bypassing Riverpod and widget tree rebuilds during high-frequency stylus input.
final class ActiveStrokeBuffer extends ChangeNotifier {
  String? _activePageId;
  InkToolKind _toolKind = InkToolKind.pen;
  InkToolConfig _config = const InkToolConfig();
  List<InkPoint> _rawPoints = const <InkPoint>[];
  List<InkPoint> _smoothedPoints = const <InkPoint>[];
  Rect _dirtyBounds = Rect.zero;

  String? _hoverPageId;
  Offset? _hoverCursorPagePos;
  InkToolKind _hoverTool = InkToolKind.pen;
  int _hoverColorValue = 0xFF1E293B;
  double _eraserRadius = 12;
  ShapeAnnotation? _previewShape;

  /// Active page receiving the in-progress stroke.
  String? get activePageId => _activePageId;

  /// Live preview shape while dragging with the Shapes tool.
  ShapeAnnotation? get previewShape => _previewShape;

  /// Page currently hovered by the pencil/highlighter/eraser cursor.
  String? get hoverPageId => _hoverPageId;

  /// Hover tip position in page coordinates.
  Offset? get hoverCursorPagePos => _hoverCursorPagePos;

  /// Active brush kind.
  InkToolKind get toolKind => _toolKind;

  /// Tool kind displayed by the hover cursor.
  InkToolKind get hoverTool => _hoverTool;

  /// Active hover nib color.
  int get hoverColorValue => _hoverColorValue;

  /// Active brush configuration.
  InkToolConfig get config => _config;

  /// Unmodified raw points accumulated so far.
  List<InkPoint> get rawPoints => _rawPoints;

  /// Smoothed points displayed on the overlay.
  List<InkPoint> get smoothedPoints => _smoothedPoints;

  /// Dirty bounding box in page coordinates for clipped repaints.
  Rect get dirtyBounds => _dirtyBounds;

  /// Current eraser tip position in page coordinates, when erasing/hovering.
  Offset? get eraserCursorPagePos =>
      _hoverTool == InkToolKind.eraser ? _hoverCursorPagePos : null;

  /// Current eraser radius in page points.
  double get eraserRadius => _eraserRadius;

  /// True when an in-progress stroke or shape preview is active.
  bool get hasActiveStroke =>
      _activePageId != null &&
      (_smoothedPoints.isNotEmpty || _previewShape != null);

  /// Updates the live preview shape on [pageId].
  void updatePreviewShape({
    required String pageId,
    required ShapeAnnotation shape,
  }) {
    _activePageId = pageId;
    _previewShape = shape;
    _rawPoints = const <InkPoint>[];
    _smoothedPoints = const <InkPoint>[];
    _dirtyBounds = shape.bounds.inflate(shape.strokeWidth + 24);
    notifyListeners();
  }

  /// Updates the active stroke overlay with minimal allocation and notifies
  /// listeners directly.
  void updateStroke({
    required String pageId,
    required InkToolKind toolKind,
    required InkToolConfig config,
    required List<InkPoint> rawPoints,
    required List<InkPoint> smoothedPoints,
  }) {
    _activePageId = pageId;
    _toolKind = toolKind;
    _config = config;
    _rawPoints = rawPoints;
    _smoothedPoints = smoothedPoints;
    if (smoothedPoints.isNotEmpty) {
      _hoverPageId = pageId;
      _hoverCursorPagePos = Offset(
        smoothedPoints.last.x,
        smoothedPoints.last.y,
      );
      _hoverTool = toolKind;
      _hoverColorValue = config.colorValue;
    }
    _dirtyBounds = InkGeometry.computeBounds(
      smoothedPoints,
      strokeWidth: config.maxWidth + 32,
    );
    notifyListeners();
  }

  /// Updates the live hover cursor (pencil, highlighter, or eraser reticle).
  void updateHoverCursor({
    required String pageId,
    required Offset? position,
    required InkToolKind tool,
    required int colorValue,
    required double eraserRadius,
  }) {
    _hoverPageId = position == null ? null : pageId;
    _hoverCursorPagePos = position;
    _hoverTool = tool;
    _hoverColorValue = colorValue;
    _eraserRadius = eraserRadius;
    notifyListeners();
  }

  /// Clears hover cursor when pointer leaves the page.
  void clearHover() {
    if (_hoverPageId == null && _hoverCursorPagePos == null) {
      return;
    }
    _hoverPageId = null;
    _hoverCursorPagePos = null;
    notifyListeners();
  }

  /// Clears the active stroke immediately after commit or cancellation.
  void clear() {
    if (_activePageId == null &&
        _smoothedPoints.isEmpty &&
        _previewShape == null) {
      return;
    }
    _activePageId = null;
    _rawPoints = const <InkPoint>[];
    _smoothedPoints = const <InkPoint>[];
    _previewShape = null;
    _dirtyBounds = Rect.zero;
    notifyListeners();
  }
}

/// Paints committed vector annotations for a single page inside a `RepaintBoundary`.
final class CompletedAnnotationsPainter extends CustomPainter {
  /// Creates a [CompletedAnnotationsPainter].
  const CompletedAnnotationsPainter({
    required this.annotations,
  });

  /// Ordered committed annotations belonging to this page.
  final List<AnnotationObject> annotations;

  @override
  void paint(Canvas canvas, Size size) {
    if (annotations.isEmpty) {
      return;
    }
    canvas
      ..save()
      ..clipRect(Offset.zero & size);

    for (final annotation in annotations) {
      switch (annotation) {
        case StrokeAnnotation(:final stroke):
          InkStrokeRenderer.paintStroke(canvas, stroke);
        case TextAnnotation():
          ObjectAnnotationRenderer.paintText(canvas, annotation);
        case ShapeAnnotation():
          ObjectAnnotationRenderer.paintShape(canvas, annotation);
        case ImageAnnotation():
          // Rendered by PageImageLayer directly beneath vector ink.
          break;
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CompletedAnnotationsPainter oldDelegate) {
    return !identical(oldDelegate.annotations, annotations);
  }
}

/// Paints the active in-progress stroke (clipped to dirty bounds) and the
/// custom pencil / highlighter / eraser tip cursor for [pageId].
final class ActiveStrokeOverlayPainter extends CustomPainter {
  /// Creates an [ActiveStrokeOverlayPainter].
  ActiveStrokeOverlayPainter({
    required this.pageId,
    required this.buffer,
    this.zoom = 1,
  }) : super(repaint: buffer);

  /// Page identifier this overlay belongs to.
  final String pageId;

  /// Shared active stroke & hover cursor notifier.
  final ActiveStrokeBuffer buffer;

  /// Current viewport zoom used to keep the pencil cursor crisp at all zoom levels.
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final hasStrokeHere =
        buffer.activePageId == pageId && buffer.hasActiveStroke;
    final hasHoverHere =
        buffer.hoverPageId == pageId && buffer.hoverCursorPagePos != null;

    if (!hasStrokeHere && !hasHoverHere) {
      return;
    }

    final pageBounds = Offset.zero & size;
    final inverseScale = (1 / zoom).clamp(0.25, 2.0);

    if (hasStrokeHere) {
      final clipRect = buffer.dirtyBounds.isEmpty
          ? pageBounds
          : pageBounds.intersect(buffer.dirtyBounds);
      if (!clipRect.isEmpty) {
        canvas
          ..save()
          ..clipRect(clipRect);
        if (buffer.previewShape != null) {
          ObjectAnnotationRenderer.paintShape(canvas, buffer.previewShape!);
        } else {
          InkStrokeRenderer.paintPoints(
            canvas,
            points: buffer.smoothedPoints,
            toolKind: buffer.toolKind,
            config: buffer.config,
          );
        }
        canvas.restore();
      }

      // While actively writing with pen or highlighter, show only a crisp nib
      // dot at the tip (hide the full pencil icon).
      if (buffer.previewShape == null &&
          buffer.smoothedPoints.isNotEmpty &&
          (buffer.toolKind == InkToolKind.pen ||
              buffer.toolKind == InkToolKind.highlighter)) {
        final last = buffer.smoothedPoints.last;
        final dotRadius = (2.0 * inverseScale).clamp(1.2, 3.0);
        canvas.drawCircle(
          Offset(last.x, last.y),
          dotRadius,
          Paint()
            ..color = Color(buffer.config.colorValue)
            ..style = PaintingStyle.fill,
        );
      }
      return;
    }

    if (hasHoverHere) {
      final pos = buffer.hoverCursorPagePos!;
      if (buffer.hoverTool == InkToolKind.eraser) {
        _paintEraserCursor(
          canvas,
          tip: pos,
          inverseScale: inverseScale,
        );
      } else if (buffer.hoverTool == InkToolKind.pen ||
          buffer.hoverTool == InkToolKind.highlighter) {
        _paintPencilCursor(
          canvas,
          tip: pos,
          color: Color(buffer.hoverColorValue),
          isHighlighter: buffer.hoverTool == InkToolKind.highlighter,
          inverseScale: inverseScale,
        );
      }
    }
  }

  static void _paintEraserCursor(
    Canvas canvas, {
    required Offset tip,
    required double inverseScale,
  }) {
    canvas
      ..save()
      ..translate(tip.dx, tip.dy)
      ..scale(inverseScale, inverseScale)
      ..rotate(-math.pi / 4);

    final body = RRect.fromRectAndRadius(
      const Rect.fromLTRB(0, -4, 16, 4),
      const Radius.circular(1.5),
    );
    const sleeve = Rect.fromLTRB(10, -4, 16, 4);

    canvas
      ..drawRRect(
        body,
        Paint()
          ..color = const Color(0xFFFCA5A5)
          ..style = PaintingStyle.fill,
      )
      ..drawRect(
        sleeve,
        Paint()
          ..color = const Color(0xFFE2E8F0)
          ..style = PaintingStyle.fill,
      )
      ..drawRRect(
        body,
        Paint()
          ..color = const Color(0xCC0F172A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      )
      ..restore();
  }

  static void _paintPencilCursor(
    Canvas canvas, {
    required Offset tip,
    required Color color,
    required bool isHighlighter,
    required double inverseScale,
  }) {
    canvas
      ..save()
      ..translate(tip.dx, tip.dy)
      ..scale(inverseScale, inverseScale)
      ..rotate(-math.pi / 4);

    final bodyLength = isHighlighter ? 17.0 : 18.0;
    final halfWidth = isHighlighter ? 3.2 : 2.3;
    const tipLength = 5.0;

    // Wooden/nib cone.
    final conePath = Path()
      ..moveTo(0, 0)
      ..lineTo(tipLength, -halfWidth)
      ..lineTo(tipLength, halfWidth)
      ..close();
    canvas.drawPath(
      conePath,
      Paint()
        ..color = const Color(0xFFFDE68A)
        ..style = PaintingStyle.fill,
    );

    // Colored pencil barrel.
    final barrelRect = Rect.fromLTRB(
      tipLength,
      -halfWidth,
      tipLength + bodyLength,
      halfWidth,
    );
    canvas.drawRect(
      barrelRect,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );

    // Crisp outline so pencil stays visible on both white & black paper.
    final outlinePaint = Paint()
      ..color = const Color(0xCC0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas
      ..drawPath(conePath, outlinePaint)
      ..drawRect(barrelRect, outlinePaint);

    // Eraser ferrule cap at back of pencil.
    if (!isHighlighter) {
      final capRect = Rect.fromLTRB(
        tipLength + bodyLength,
        -halfWidth,
        tipLength + bodyLength + 3,
        halfWidth,
      );
      canvas
        ..drawRect(capRect, Paint()..color = const Color(0xFFFCA5A5))
        ..drawRect(capRect, outlinePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ActiveStrokeOverlayPainter oldDelegate) {
    return oldDelegate.pageId != pageId ||
        oldDelegate.buffer != buffer ||
        oldDelegate.zoom != zoom;
  }
}
