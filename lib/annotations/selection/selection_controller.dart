import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/selection/annotation_transform.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';

/// Marquee geometry mode for the Select tool.
enum SelectionMode {
  /// Axis-aligned rectangular drag selection.
  rectangle,

  /// Freehand polygon lasso drag selection.
  lasso,
}

/// Interactive handle identifiers around the selection bounding box.
enum SelectionHandle {
  /// Move interior.
  move,

  /// Top-left corner scale handle.
  topLeft,

  /// Top-center edge scale handle.
  topCenter,

  /// Top-right corner scale handle.
  topRight,

  /// Middle-left edge scale handle.
  middleLeft,

  /// Middle-right edge scale handle.
  middleRight,

  /// Bottom-left corner scale handle.
  bottomLeft,

  /// Bottom-center edge scale handle.
  bottomCenter,

  /// Bottom-right corner scale handle.
  bottomRight,

  /// Circular rotation handle above top-center.
  rotate,
}

/// Immutable state for annotation selection, active marquee/lasso, clipboard,
/// and live transform previews.
@immutable
final class SelectionState {
  /// Creates a [SelectionState].
  const SelectionState({
    this.selectionMode = SelectionMode.rectangle,
    this.selectedPageId,
    this.selectedIds = const <String>{},
    this.marqueeRect,
    this.lassoPoints = const <Offset>[],
    this.clipboard = const <AnnotationObject>[],
    this.activeHandle,
    this.previewBounds,
    this.previewRotationRadians = 0,
  });

  /// Active drag selection mode (`rectangle` or `lasso`).
  final SelectionMode selectionMode;

  /// Page containing the current selection.
  final String? selectedPageId;

  /// Selected annotation IDs on [selectedPageId].
  final Set<String> selectedIds;

  /// Active rectangular drag marquee in page coordinates.
  final Rect? marqueeRect;

  /// Active freehand lasso vertices in page coordinates.
  final List<Offset> lassoPoints;

  /// In-app clipboard for Copy / Cut / Paste across pages.
  final List<AnnotationObject> clipboard;

  /// Active transform handle while dragging.
  final SelectionHandle? activeHandle;

  /// Live transformed bounding box during move/resize drags.
  final Rect? previewBounds;

  /// Live rotation angle delta during rotation drag.
  final double previewRotationRadians;

  /// True when at least one annotation is selected.
  bool get hasSelection => selectedIds.isNotEmpty && selectedPageId != null;

  /// Returns a copy with overridden properties.
  SelectionState copyWith({
    SelectionMode? selectionMode,
    String? selectedPageId,
    bool clearPageId = false,
    Set<String>? selectedIds,
    Rect? marqueeRect,
    bool clearMarquee = false,
    List<Offset>? lassoPoints,
    List<AnnotationObject>? clipboard,
    SelectionHandle? activeHandle,
    bool clearHandle = false,
    Rect? previewBounds,
    bool clearPreviewBounds = false,
    double? previewRotationRadians,
  }) {
    return SelectionState(
      selectionMode: selectionMode ?? this.selectionMode,
      selectedPageId:
          clearPageId ? null : (selectedPageId ?? this.selectedPageId),
      selectedIds: selectedIds ?? this.selectedIds,
      marqueeRect: clearMarquee ? null : (marqueeRect ?? this.marqueeRect),
      lassoPoints: lassoPoints ?? this.lassoPoints,
      clipboard: clipboard ?? this.clipboard,
      activeHandle: clearHandle ? null : (activeHandle ?? this.activeHandle),
      previewBounds:
          clearPreviewBounds ? null : (previewBounds ?? this.previewBounds),
      previewRotationRadians:
          previewRotationRadians ?? this.previewRotationRadians,
    );
  }
}

/// Manages annotation selection, transforms (move/resize/rotate/recolor/z-order/
/// grouping), clipboard operations, and undo/redo integration.
final class SelectionController extends Notifier<SelectionState> {
  Offset? _dragStartPagePos;
  Rect? _dragStartBounds;
  bool _isDraggingMarquee = false;

  @override
  SelectionState build() => const SelectionState();

  DocumentController get _docController =>
      ref.read(documentControllerProvider.notifier);

  NotebookPage? _findPage(String? pageId) {
    final doc = ref.read(documentControllerProvider).activeDocument;
    if (doc == null || pageId == null) {
      return null;
    }
    return doc.pages.where((p) => p.id == pageId).firstOrNull;
  }

  /// Switches between rectangular marquee and freehand lasso selection.
  void setSelectionMode(SelectionMode mode) {
    state = state.copyWith(selectionMode: mode);
  }

  /// Selects all annotations on [page].
  void selectAllOnPage(NotebookPage page) {
    if (page.annotations.isEmpty) {
      clearSelection();
      return;
    }
    state = state.copyWith(
      selectedPageId: page.id,
      selectedIds: <String>{for (final a in page.annotations) a.id},
      clearMarquee: true,
      lassoPoints: const <Offset>[],
    );
  }

  /// Clears any active selection and drag previews.
  void clearSelection() {
    _dragStartPagePos = null;
    _dragStartBounds = null;
    _isDraggingMarquee = false;
    state = state.copyWith(
      clearPageId: true,
      selectedIds: const <String>{},
      clearMarquee: true,
      lassoPoints: const <Offset>[],
      clearHandle: true,
      clearPreviewBounds: true,
      previewRotationRadians: 0,
    );
  }

  /// Returns currently selected [AnnotationObject]s on `selectedPageId`.
  List<AnnotationObject> selectedObjects() {
    final page = _findPage(state.selectedPageId);
    if (page == null || state.selectedIds.isEmpty) {
      return const <AnnotationObject>[];
    }
    return page.annotations
        .where((a) => state.selectedIds.contains(a.id))
        .toList();
  }

  /// Hit-tests active selection handles or any annotation on [page], returning
  /// `true` if a direct drag/transform started without starting a marquee.
  bool tryStartDirectDrag(
    NotebookPage page,
    Offset pagePos, {
    bool additive = false,
  }) {
    final selected =
        state.selectedPageId == page.id ? selectedObjects() : const <AnnotationObject>[];
    if (selected.isNotEmpty) {
      final bounds = AnnotationTransformMath.computeSelectionBounds(selected);
      final handle = _hitTestHandle(bounds, pagePos);
      if (handle != null) {
        _dragStartPagePos = pagePos;
        _dragStartBounds = bounds;
        _isDraggingMarquee = false;
        state = state.copyWith(
          activeHandle: handle,
          previewBounds: bounds,
          previewRotationRadians: 0,
        );
        return true;
      }
    }

    final hit = AnnotationTransformMath.hitTestTopmost(page.annotations, pagePos);
    if (hit != null) {
      final expandedIds = _expandGroupIds(page, hit);
      final nextIds = additive && state.selectedPageId == page.id
          ? <String>{...state.selectedIds, ...expandedIds}
          : expandedIds;
      final nextSelected =
          page.annotations.where((a) => nextIds.contains(a.id)).toList();
      final bounds = AnnotationTransformMath.computeSelectionBounds(nextSelected);

      _dragStartPagePos = pagePos;
      _dragStartBounds = bounds;
      _isDraggingMarquee = false;

      state = state.copyWith(
        selectedPageId: page.id,
        selectedIds: nextIds,
        activeHandle: SelectionHandle.move,
        previewBounds: bounds,
        previewRotationRadians: 0,
        clearMarquee: true,
        lassoPoints: const <Offset>[],
      );
      return true;
    }
    return false;
  }

  /// Hit-tests handles on the current selection box, then annotations, else
  /// begins a rectangular or lasso marquee drag.
  void handlePointerDown(NotebookPage page, Offset pagePos, {bool additive = false}) {
    if (tryStartDirectDrag(page, pagePos, additive: additive)) {
      return;
    }

    // Clicked empty space -> start marquee or lasso.
    _dragStartPagePos = pagePos;
    _dragStartBounds = null;
    _isDraggingMarquee = true;
    state = state.copyWith(
      selectedPageId: page.id,
      selectedIds: additive ? state.selectedIds : const <String>{},
      clearHandle: true,
      clearPreviewBounds: true,
      previewRotationRadians: 0,
      marqueeRect: state.selectionMode == SelectionMode.rectangle
          ? Rect.fromPoints(pagePos, pagePos)
          : null,
      clearMarquee: state.selectionMode != SelectionMode.rectangle,
      lassoPoints: state.selectionMode == SelectionMode.lasso
          ? <Offset>[pagePos]
          : const <Offset>[],
    );
  }

  /// Updates live marquee/lasso or live move/resize/rotate preview.
  void handlePointerMove(NotebookPage page, Offset pagePos) {
    if (_dragStartPagePos == null) {
      return;
    }
    if (_isDraggingMarquee) {
      if (state.selectionMode == SelectionMode.rectangle) {
        state = state.copyWith(
          marqueeRect: Rect.fromPoints(_dragStartPagePos!, pagePos),
        );
      } else {
        state = state.copyWith(
          lassoPoints: <Offset>[...state.lassoPoints, pagePos],
        );
      }
      return;
    }

    final handle = state.activeHandle;
    final startBounds = _dragStartBounds;
    if (handle == null || startBounds == null) {
      return;
    }

    if (handle == SelectionHandle.rotate) {
      final center = startBounds.center;
      final startAngle = math.atan2(
        _dragStartPagePos!.dy - center.dy,
        _dragStartPagePos!.dx - center.dx,
      );
      final currentAngle = math.atan2(
        pagePos.dy - center.dy,
        pagePos.dx - center.dx,
      );
      state = state.copyWith(previewRotationRadians: currentAngle - startAngle);
      return;
    }

    final delta = pagePos - _dragStartPagePos!;
    if (handle == SelectionHandle.move) {
      var moved = startBounds.shift(delta);
      final snap = ref.read(settingsControllerProvider).settings.snapToGrid;
      if (snap) {
        moved = _snapRect(moved, page);
      }
      state = state.copyWith(previewBounds: moved);
      return;
    }

    final resized = _computeResizedRect(startBounds, handle, delta);
    state = state.copyWith(previewBounds: resized);
  }

  /// Finalizes marquee selection or commits the transform via undoable command.
  void handlePointerUp(NotebookPage page) {
    if (_dragStartPagePos == null) {
      return;
    }

    if (_isDraggingMarquee) {
      final matchedIds = <String>{...state.selectedIds};
      if (state.selectionMode == SelectionMode.rectangle &&
          state.marqueeRect != null) {
        final rect = state.marqueeRect!;
        for (final obj in page.annotations) {
          if (AnnotationTransformMath.isAnnotationInRect(obj, rect)) {
            matchedIds.addAll(_expandGroupIds(page, obj));
          }
        }
      } else if (state.selectionMode == SelectionMode.lasso &&
          state.lassoPoints.length >= 3) {
        for (final obj in page.annotations) {
          if (AnnotationTransformMath.isAnnotationInLasso(
            obj,
            state.lassoPoints,
          )) {
            matchedIds.addAll(_expandGroupIds(page, obj));
          }
        }
      }

      _dragStartPagePos = null;
      _dragStartBounds = null;
      _isDraggingMarquee = false;
      state = state.copyWith(
        selectedPageId: matchedIds.isEmpty ? null : page.id,
        clearPageId: matchedIds.isEmpty,
        selectedIds: matchedIds,
        clearMarquee: true,
        lassoPoints: const <Offset>[],
      );
      return;
    }

    final handle = state.activeHandle;
    final startBounds = _dragStartBounds;
    final previewBounds = state.previewBounds;
    final rotDelta = state.previewRotationRadians;

    _dragStartPagePos = null;
    _dragStartBounds = null;

    if (handle != null && startBounds != null) {
      if (handle == SelectionHandle.rotate && rotDelta.abs() > 0.01) {
        _commitTransform(
          page,
          description: 'Rotate selection',
          transform: (obj) => AnnotationTransformMath.rotate(
            obj,
            pivot: startBounds.center,
            deltaRadians: rotDelta,
          ),
        );
      } else if (handle == SelectionHandle.move &&
          previewBounds != null &&
          (previewBounds.topLeft - startBounds.topLeft).distance > 0.5) {
        final delta = previewBounds.topLeft - startBounds.topLeft;
        _commitTransform(
          page,
          description: 'Move selection',
          transform: (obj) => AnnotationTransformMath.translate(obj, delta),
        );
      } else if (handle != SelectionHandle.move &&
          handle != SelectionHandle.rotate &&
          previewBounds != null &&
          previewBounds != startBounds) {
        _commitTransform(
          page,
          description: 'Resize selection',
          transform: (obj) => AnnotationTransformMath.scale(
            obj,
            oldGroupBounds: startBounds,
            newGroupBounds: previewBounds,
          ),
        );
      }
    }

    state = state.copyWith(
      clearHandle: true,
      clearPreviewBounds: true,
      previewRotationRadians: 0,
    );
  }

  /// Moves the active selection onto a different [targetPage] shifted by
  /// [pageLocalDelta] (computed from source to destination page coords) in one
  /// undoable action.
  void commitCrossPageMove({
    required NotebookPage sourcePage,
    required NotebookPage targetPage,
    required Offset pageLocalDelta,
  }) {
    final selected = selectedObjects();
    _dragStartPagePos = null;
    _dragStartBounds = null;
    _isDraggingMarquee = false;

    if (selected.isEmpty || sourcePage.id == targetPage.id) {
      state = state.copyWith(
        clearHandle: true,
        clearPreviewBounds: true,
        previewRotationRadians: 0,
      );
      return;
    }

    final moved = selected
        .map((obj) => AnnotationTransformMath.translate(obj, pageLocalDelta))
        .toList();
    _docController.moveAnnotationsBetweenPages(
      sourcePageId: sourcePage.id,
      targetPageId: targetPage.id,
      annotationIds: state.selectedIds,
      movedAnnotations: moved,
    );
    state = state.copyWith(
      selectedPageId: targetPage.id,
      clearHandle: true,
      clearPreviewBounds: true,
      previewRotationRadians: 0,
    );
  }

  /// Deletes all currently selected annotations via undoable command.
  void deleteSelected() {
    final pageId = state.selectedPageId;
    if (pageId == null || state.selectedIds.isEmpty) {
      return;
    }
    _docController.deleteAnnotationsByIds(pageId, state.selectedIds);
    clearSelection();
  }

  /// Duplicates selected annotations on the active page with an offset.
  void duplicateSelected() {
    final page = _findPage(state.selectedPageId);
    final selected = selectedObjects();
    if (page == null || selected.isEmpty) {
      return;
    }
    final nextZ = page.annotations.isEmpty
        ? 0
        : page.annotations.map((a) => a.zOrder).reduce(math.max) + 1;
    final clones = AnnotationTransformMath.cloneWithNewIds(
      selected,
      ref.read(idGeneratorProvider),
      targetPageId: page.id,
      startZOrder: nextZ,
    );
    _docController.insertAnnotations(
      description: 'Duplicate ${clones.length} annotation(s)',
      pageId: page.id,
      annotations: clones,
    );
    state = state.copyWith(
      selectedPageId: page.id,
      selectedIds: <String>{for (final c in clones) c.id},
    );
  }

  /// Copies selected annotations to the in-app clipboard.
  void copySelected() {
    final selected = selectedObjects();
    if (selected.isEmpty) {
      return;
    }
    state = state.copyWith(clipboard: List<AnnotationObject>.unmodifiable(selected));
  }

  /// Copies and deletes selected annotations.
  void cutSelected() {
    copySelected();
    deleteSelected();
  }

  /// Pastes clipboard annotations onto [targetPage].
  void pasteOntoPage(NotebookPage targetPage) {
    if (state.clipboard.isEmpty) {
      return;
    }
    final nextZ = targetPage.annotations.isEmpty
        ? 0
        : targetPage.annotations.map((a) => a.zOrder).reduce(math.max) + 1;
    final pasted = AnnotationTransformMath.cloneWithNewIds(
      state.clipboard,
      ref.read(idGeneratorProvider),
      targetPageId: targetPage.id,
      startZOrder: nextZ,
    );
    _docController.insertAnnotations(
      description: 'Paste ${pasted.length} annotation(s)',
      pageId: targetPage.id,
      annotations: pasted,
    );
    state = state.copyWith(
      selectedPageId: targetPage.id,
      selectedIds: <String>{for (final p in pasted) p.id},
    );
  }

  /// Changes color, opacity, or stroke width for all selected annotations.
  void restyleSelected({
    int? colorValue,
    double? opacity,
    double? baseWidth,
  }) {
    final page = _findPage(state.selectedPageId);
    if (page == null || state.selectedIds.isEmpty) {
      return;
    }
    _commitTransform(
      page,
      description: 'Restyle selection',
      transform: (obj) => AnnotationTransformMath.restyle(
        obj,
        colorValue: colorValue,
        opacity: opacity,
        baseWidth: baseWidth,
      ),
    );
  }

  /// Moves selected annotations above all other annotations on the page.
  void bringToFront() => _reorderZOrder(toFront: true);

  /// Moves selected annotations behind all other annotations on the page.
  void sendToBack() => _reorderZOrder(toFront: false);

  /// Assigns a shared `groupId` to the selected annotations.
  void groupSelected() {
    final page = _findPage(state.selectedPageId);
    if (page == null || state.selectedIds.length < 2) {
      return;
    }
    final groupId = ref.read(idGeneratorProvider).nextId();
    _commitTransform(
      page,
      description: 'Group annotations',
      transform: (obj) => _withGroupId(obj, groupId),
    );
  }

  /// Clears `groupId` on selected annotations.
  void ungroupSelected() {
    final page = _findPage(state.selectedPageId);
    if (page == null || state.selectedIds.isEmpty) {
      return;
    }
    _commitTransform(
      page,
      description: 'Ungroup annotations',
      transform: (obj) => _withGroupId(obj, null, clear: true),
    );
  }

  void _reorderZOrder({required bool toFront}) {
    final page = _findPage(state.selectedPageId);
    if (page == null || state.selectedIds.isEmpty) {
      return;
    }
    final selected = <AnnotationObject>[];
    final others = <AnnotationObject>[];
    for (final obj in page.annotations) {
      if (state.selectedIds.contains(obj.id)) {
        selected.add(obj);
      } else {
        others.add(obj);
      }
    }
    final reordered = toFront
        ? <AnnotationObject>[...others, ...selected]
        : <AnnotationObject>[...selected, ...others];
    final withZ = <AnnotationObject>[
      for (var i = 0; i < reordered.length; i++) _withZOrder(reordered[i], i),
    ];

    _docController.replacePageAnnotations(
      description: toFront ? 'Bring to front' : 'Send to back',
      pageId: page.id,
      beforeAnnotations: page.annotations,
      afterAnnotations: withZ,
    );
  }

  void _commitTransform(
    NotebookPage page, {
    required String description,
    required AnnotationObject Function(AnnotationObject obj) transform,
  }) {
    final next = <AnnotationObject>[
      for (final obj in page.annotations)
        if (state.selectedIds.contains(obj.id)) transform(obj) else obj,
    ];
    _docController.replacePageAnnotations(
      description: description,
      pageId: page.id,
      beforeAnnotations: page.annotations,
      afterAnnotations: next,
    );
  }

  static Set<String> _expandGroupIds(NotebookPage page, AnnotationObject hit) {
    final groupId = switch (hit) {
      StrokeAnnotation(:final stroke) => stroke.metadata['groupId'] as String?,
      TextAnnotation() || ShapeAnnotation() || ImageAnnotation() => hit.groupId,
    };
    if (groupId == null) {
      return <String>{hit.id};
    }
    return <String>{
      for (final obj in page.annotations)
        if (_groupIdOf(obj) == groupId) obj.id,
    };
  }

  static String? _groupIdOf(AnnotationObject obj) => switch (obj) {
        StrokeAnnotation(:final stroke) => stroke.metadata['groupId'] as String?,
        TextAnnotation() || ShapeAnnotation() || ImageAnnotation() => obj.groupId,
      };

  static AnnotationObject _withGroupId(
    AnnotationObject obj,
    String? groupId, {
    bool clear = false,
  }) {
    return switch (obj) {
      StrokeAnnotation(:final stroke) => () {
          final meta = Map<String, Object?>.from(stroke.metadata);
          if (clear || groupId == null) {
            meta.remove('groupId');
          } else {
            meta['groupId'] = groupId;
          }
          return StrokeAnnotation(stroke: stroke.copyWith(metadata: meta));
        }(),
      TextAnnotation() =>
        obj.copyWith(groupId: groupId, clearGroupId: clear),
      ShapeAnnotation() =>
        obj.copyWith(groupId: groupId, clearGroupId: clear),
      ImageAnnotation() =>
        obj.copyWith(groupId: groupId, clearGroupId: clear),
    };
  }

  static AnnotationObject _withZOrder(AnnotationObject obj, int z) {
    return switch (obj) {
      StrokeAnnotation(:final stroke) =>
        StrokeAnnotation(stroke: stroke.copyWith(zOrder: z)),
      TextAnnotation() => obj.copyWith(zOrder: z),
      ShapeAnnotation() => obj.copyWith(zOrder: z),
      ImageAnnotation() => obj.copyWith(zOrder: z),
    };
  }

  static SelectionHandle? _hitTestHandle(Rect bounds, Offset pos) {
    const hitRadius = 10.0;
    final rotHandle = Offset(bounds.center.dx, bounds.top - 22);
    if ((pos - rotHandle).distance <= hitRadius) {
      return SelectionHandle.rotate;
    }

    final handlePoints = <SelectionHandle, Offset>{
      SelectionHandle.topLeft: bounds.topLeft,
      SelectionHandle.topCenter: bounds.topCenter,
      SelectionHandle.topRight: bounds.topRight,
      SelectionHandle.middleLeft: bounds.centerLeft,
      SelectionHandle.middleRight: bounds.centerRight,
      SelectionHandle.bottomLeft: bounds.bottomLeft,
      SelectionHandle.bottomCenter: bounds.bottomCenter,
      SelectionHandle.bottomRight: bounds.bottomRight,
    };

    for (final entry in handlePoints.entries) {
      if ((pos - entry.value).distance <= hitRadius) {
        return entry.key;
      }
    }

    if (bounds.inflate(6).contains(pos)) {
      return SelectionHandle.move;
    }
    return null;
  }

  static Rect _computeResizedRect(
    Rect start,
    SelectionHandle handle,
    Offset delta,
  ) {
    var left = start.left;
    var top = start.top;
    var right = start.right;
    var bottom = start.bottom;

    switch (handle) {
      case SelectionHandle.topLeft:
        left += delta.dx;
        top += delta.dy;
      case SelectionHandle.topCenter:
        top += delta.dy;
      case SelectionHandle.topRight:
        right += delta.dx;
        top += delta.dy;
      case SelectionHandle.middleLeft:
        left += delta.dx;
      case SelectionHandle.middleRight:
        right += delta.dx;
      case SelectionHandle.bottomLeft:
        left += delta.dx;
        bottom += delta.dy;
      case SelectionHandle.bottomCenter:
        bottom += delta.dy;
      case SelectionHandle.bottomRight:
        right += delta.dx;
        bottom += delta.dy;
      case SelectionHandle.move:
      case SelectionHandle.rotate:
        break;
    }

    const minSize = 12.0;
    if (right - left < minSize) {
      right = left + minSize;
    }
    if (bottom - top < minSize) {
      bottom = top + minSize;
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  static Rect _snapRect(Rect rect, NotebookPage page) {
    const grid = 16.0;
    const edgeSnap = 8.0;
    var dx = (rect.left / grid).round() * grid - rect.left;
    var dy = (rect.top / grid).round() * grid - rect.top;

    if (rect.left.abs() < edgeSnap) {
      dx = -rect.left;
    } else if ((page.width - rect.right).abs() < edgeSnap) {
      dx = page.width - rect.right;
    }
    if (rect.top.abs() < edgeSnap) {
      dy = -rect.top;
    } else if ((page.height - rect.bottom).abs() < edgeSnap) {
      dy = page.height - rect.bottom;
    }
    return rect.shift(Offset(dx, dy));
  }
}

/// Riverpod provider for [SelectionController].
final selectionControllerProvider =
    NotifierProvider<SelectionController, SelectionState>(
  SelectionController.new,
);
