import 'package:flutter/services.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/input/input_policy_filter.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/rendering/ink_painters.dart';
import 'package:inkdesk/ink/smoothing/ink_geometry.dart';
import 'package:inkdesk/ink/smoothing/ink_smoother.dart';
import 'package:inkdesk/ink/tools/ink_tool_settings.dart';

/// Stateful per-gesture ink/eraser session coordinator for a page surface.
///
/// Decouples raw high-frequency pointer streams from Riverpod/widget rebuilds by
/// mutating [ActiveStrokeBuffer] directly and committing finished strokes or
/// batched erase sets only on pointer-up.
final class InkDrawingSession {
  /// Creates an [InkDrawingSession].
  InkDrawingSession({
    required this.activeStrokeBuffer,
    required this.policyFilter,
    required this.idGenerator,
  });

  /// Shared low-latency active overlay notifier.
  final ActiveStrokeBuffer activeStrokeBuffer;

  /// Palm-rejection and input policy filter.
  final InputPolicyFilter policyFilter;

  /// Unique ID generator for committed strokes.
  final IdGenerator idGenerator;

  String? _activePageId;
  int? _activePointerId;
  InkToolKind? _sessionTool;
  InkToolConfig _sessionConfig = const InkToolConfig();
  final List<InkPoint> _rawPoints = <InkPoint>[];
  final Set<String> _erasedIdsInGesture = <String>{};
  final List<({int index, AnnotationObject annotation})> _erasedBatch =
      <({int index, AnnotationObject annotation})>[];

  /// Number of raw points collected in the active stroke.
  int get activePointCount => _rawPoints.length;

  /// Whether a drawing or erasing gesture is currently in progress.
  bool get isGestureActive => _activePointerId != null;

  bool get _isShiftPressed {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.shiftLeft) ||
        keys.contains(LogicalKeyboardKey.shiftRight);
  }

  /// Handles pointer hover for eraser reticle display and palm-rejection tracking.
  void handleHover({
    required NotebookPage page,
    required Offset pageLocalPosition,
    required StylusInputSample sample,
    required InkToolKind activeTool,
    required InkToolSettingsState toolSettings,
    required InputPolicy inputPolicy,
    required bool palmRejectionEnabled,
  }) {
    policyFilter.evaluate(
      sample,
      policy: inputPolicy,
      palmRejectionEnabled: palmRejectionEnabled,
    );

    if (isGestureActive) {
      return;
    }

    final effectiveTool = sample.pointerKind == PointerKind.eraserTip
        ? InkToolKind.eraser
        : activeTool;
    if ((effectiveTool == InkToolKind.eraser ||
            effectiveTool == InkToolKind.pen ||
            effectiveTool == InkToolKind.highlighter) &&
        _isInsidePage(page, pageLocalPosition)) {
      final colorValue = effectiveTool == InkToolKind.highlighter
          ? toolSettings.highlighterConfig.colorValue
          : toolSettings.penConfig.colorValue;
      activeStrokeBuffer.updateHoverCursor(
        pageId: page.id,
        position: pageLocalPosition,
        tool: effectiveTool,
        colorValue: colorValue,
        eraserRadius: toolSettings.eraserRadius,
      );
    } else {
      activeStrokeBuffer.clearHover();
    }
  }

  /// Starts a drawing or erasing gesture if [sample] passes [policyFilter].
  /// Returns `(accepted, wasPalmRejected)`.
  ({PointerAcceptance acceptance, bool wasPalmRejected}) handlePointerDown({
    required int pointerId,
    required NotebookPage page,
    required Offset pageLocalPosition,
    required StylusInputSample sample,
    required InkToolKind activeTool,
    required InkToolSettingsState toolSettings,
    required InputPolicy inputPolicy,
    required bool palmRejectionEnabled,
    required void Function(
      String pageId,
      List<({int index, AnnotationObject annotation})> erased,
    ) onEraseBatchStep,
  }) {
    final acceptance = policyFilter.evaluate(
      sample,
      policy: inputPolicy,
      palmRejectionEnabled: palmRejectionEnabled,
    );
    final palmRejected =
        acceptance == PointerAcceptance.ignore &&
        sample.pointerKind == PointerKind.touch &&
        palmRejectionEnabled;

    if (acceptance != PointerAcceptance.allowDrawing) {
      return (acceptance: acceptance, wasPalmRejected: palmRejected);
    }

    // Inverted stylus eraser tip overrides active pen/highlighter cleanly.
    final resolvedTool = sample.pointerKind == PointerKind.eraserTip
        ? InkToolKind.eraser
        : activeTool;

    if (resolvedTool != InkToolKind.pen &&
        resolvedTool != InkToolKind.highlighter &&
        resolvedTool != InkToolKind.eraser) {
      return (acceptance: acceptance, wasPalmRejected: false);
    }

    if (!_isInsidePage(page, pageLocalPosition)) {
      return (acceptance: acceptance, wasPalmRejected: false);
    }

    _activePointerId = pointerId;
    _activePageId = page.id;
    _sessionTool = resolvedTool;
    _rawPoints.clear();
    _erasedIdsInGesture.clear();
    _erasedBatch.clear();

    if (resolvedTool == InkToolKind.eraser) {
      activeStrokeBuffer.updateHoverCursor(
        pageId: page.id,
        position: pageLocalPosition,
        tool: InkToolKind.eraser,
        colorValue: 0xFFEF4444,
        eraserRadius: toolSettings.eraserRadius,
      );
      _eraseIntersecting(
        page: page,
        pagePos: pageLocalPosition,
        toolSettings: toolSettings,
        onEraseBatchStep: onEraseBatchStep,
      );
      return (acceptance: acceptance, wasPalmRejected: false);
    }

    _sessionConfig = resolvedTool == InkToolKind.highlighter
        ? toolSettings.highlighterConfig
        : toolSettings.penConfig;

    final firstPoint = _toInkPoint(pageLocalPosition, sample);
    _rawPoints.add(firstPoint);
    activeStrokeBuffer.updateStroke(
      pageId: page.id,
      toolKind: resolvedTool,
      config: _sessionConfig,
      rawPoints: List<InkPoint>.unmodifiable(_rawPoints),
      smoothedPoints: List<InkPoint>.unmodifiable(_rawPoints),
    );
    return (acceptance: acceptance, wasPalmRejected: false);
  }

  /// Appends a move sample to the active stroke or sweeps the eraser.
  void handlePointerMove({
    required int pointerId,
    required NotebookPage page,
    required Offset pageLocalPosition,
    required StylusInputSample sample,
    required InkToolSettingsState toolSettings,
    required void Function(
      String pageId,
      List<({int index, AnnotationObject annotation})> erased,
    ) onEraseBatchStep,
  }) {
    if (_activePointerId != pointerId || _activePageId != page.id) {
      return;
    }

    if (_sessionTool == InkToolKind.eraser) {
      activeStrokeBuffer.updateHoverCursor(
        pageId: page.id,
        position: pageLocalPosition,
        tool: InkToolKind.eraser,
        colorValue: 0xFFEF4444,
        eraserRadius: toolSettings.eraserRadius,
      );
      _eraseIntersecting(
        page: page,
        pagePos: pageLocalPosition,
        toolSettings: toolSettings,
        onEraseBatchStep: onEraseBatchStep,
      );
      return;
    }

    final clampedPos = Offset(
      pageLocalPosition.dx.clamp(0, page.width),
      pageLocalPosition.dy.clamp(0, page.height),
    );
    final candidate = _toInkPoint(clampedPos, sample);

    final isStraightLine =
        _sessionConfig.straightLineMode || _isShiftPressed;

    if (isStraightLine && _rawPoints.isNotEmpty) {
      final constrained = InkGeometry.constrainLineEnd(
        _rawPoints.first,
        candidate,
        snapAngles: _isShiftPressed,
      );
      final linePoints = <InkPoint>[_rawPoints.first, constrained];
      if (_rawPoints.length == 1) {
        _rawPoints.add(constrained);
      } else {
        _rawPoints[1] = constrained;
      }
      activeStrokeBuffer.updateStroke(
        pageId: page.id,
        toolKind: _sessionTool!,
        config: _sessionConfig,
        rawPoints: List<InkPoint>.unmodifiable(linePoints),
        smoothedPoints: List<InkPoint>.unmodifiable(linePoints),
      );
      return;
    }

    if (_rawPoints.isNotEmpty &&
        !InkSmoother.shouldAcceptSample(_rawPoints.last, candidate)) {
      return;
    }

    _rawPoints.add(candidate);
    final smoothed = InkSmoother.smooth(
      _rawPoints,
      smoothingStrength: _sessionConfig.smoothingStrength,
      subdivisionsPerSegment: 2,
    );
    activeStrokeBuffer.updateStroke(
      pageId: page.id,
      toolKind: _sessionTool!,
      config: _sessionConfig,
      rawPoints: List<InkPoint>.unmodifiable(_rawPoints),
      smoothedPoints: smoothed,
    );
  }

  /// Finalizes the active stroke or batched erase command on pointer-up.
  void handlePointerUp({
    required int pointerId,
    required NotebookPage page,
    required void Function(String pageId, InkStroke stroke) onCommitStroke,
    required void Function(
      String pageId,
      List<({int index, AnnotationObject annotation})> erasedBatch,
    ) onCommitEraseBatch,
  }) {
    if (_activePointerId != pointerId || _activePageId != page.id) {
      return;
    }

    final tool = _sessionTool;
    if (tool == InkToolKind.eraser) {
      if (_erasedBatch.isNotEmpty) {
        onCommitEraseBatch(
          page.id,
          List<({int index, AnnotationObject annotation})>.unmodifiable(
            _erasedBatch,
          ),
        );
      }
      _resetSession();
      return;
    }

    if ((tool == InkToolKind.pen || tool == InkToolKind.highlighter) &&
        _rawPoints.isNotEmpty) {
      final isStraight = _sessionConfig.straightLineMode || _isShiftPressed;
      final rawCopy = List<InkPoint>.unmodifiable(_rawPoints);
      final smoothed = isStraight || rawCopy.length < 3
          ? rawCopy
          : InkSmoother.smooth(
              rawCopy,
              smoothingStrength: _sessionConfig.smoothingStrength,
            );

      final bounds = InkGeometry.computeBounds(
        smoothed,
        strokeWidth: _sessionConfig.maxWidth,
      );
      final now = DateTime.now().toUtc();
      final nextZ = page.annotations.isEmpty
          ? 0
          : page.annotations
                  .map((a) => a.zOrder)
                  .reduce((a, b) => a > b ? a : b) +
              1;

      final stroke = InkStroke(
        id: idGenerator.nextId(),
        pageId: page.id,
        toolType: tool!,
        colorValue: _sessionConfig.colorValue,
        baseWidth: _sessionConfig.baseWidth,
        opacity: _sessionConfig.opacity,
        blendMode: tool == InkToolKind.highlighter ? 'multiply' : 'srcOver',
        zOrder: nextZ,
        createdAt: now,
        updatedAt: now,
        rawPoints: rawCopy,
        smoothedPoints: smoothed,
        bounds: bounds,
        metadata: <String, Object?>{
          'pressureBehavior': _sessionConfig.pressureBehavior.name,
        },
      );
      onCommitStroke(page.id, stroke);
    }

    _resetSession();
  }

  /// Cancels an active gesture safely without committing incomplete ink.
  void handlePointerCancel(int pointerId) {
    if (_activePointerId == pointerId) {
      _resetSession();
    }
  }

  void _eraseIntersecting({
    required NotebookPage page,
    required Offset pagePos,
    required InkToolSettingsState toolSettings,
    required void Function(
      String pageId,
      List<({int index, AnnotationObject annotation})> erased,
    ) onEraseBatchStep,
  }) {
    final radius = toolSettings.eraserRadius;
    final newlyHit = <({int index, AnnotationObject annotation})>[];

    for (var i = 0; i < page.annotations.length; i++) {
      final obj = page.annotations[i];
      if (_erasedIdsInGesture.contains(obj.id)) {
        continue;
      }
      final hit = switch (obj) {
        StrokeAnnotation(:final stroke) =>
          InkGeometry.doesStrokeIntersectCircle(stroke, pagePos, radius),
        TextAnnotation() ||
        ShapeAnnotation() ||
        ImageAnnotation() =>
          InkGeometry.doesBoundsIntersectCircle(obj.bounds, pagePos, radius),
      };
      if (hit) {
        _erasedIdsInGesture.add(obj.id);
        final item = (index: i, annotation: obj);
        _erasedBatch.add(item);
        newlyHit.add(item);
      }
    }

    if (newlyHit.isNotEmpty) {
      onEraseBatchStep(page.id, newlyHit);
    }
  }

  void _resetSession() {
    _activePointerId = null;
    _activePageId = null;
    _sessionTool = null;
    _rawPoints.clear();
    _erasedIdsInGesture.clear();
    _erasedBatch.clear();
    activeStrokeBuffer.clear();
  }

  static bool _isInsidePage(NotebookPage page, Offset pos) {
    return pos.dx >= -4 &&
        pos.dy >= -4 &&
        pos.dx <= page.width + 4 &&
        pos.dy <= page.height + 4;
  }

  static InkPoint _toInkPoint(Offset pagePos, StylusInputSample sample) {
    return InkPoint(
      x: pagePos.dx,
      y: pagePos.dy,
      pressure: sample.pressure,
      tiltX: sample.tiltX,
      tiltY: sample.tiltY,
      orientation: sample.orientation,
      barrelRotation: sample.barrelRotation,
      timestampMicros: sample.timestampMicros,
      pointerKind: sample.pointerKind,
      deviceId: sample.deviceId,
    );
  }
}
