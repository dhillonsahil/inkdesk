import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/rendering/page_image_layer.dart';
import 'package:inkdesk/annotations/rendering/selection_overlay_painter.dart';
import 'package:inkdesk/annotations/selection/annotation_transform.dart';
import 'package:inkdesk/annotations/selection/selection_controller.dart';
import 'package:inkdesk/annotations/tools/object_tool_settings.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/controllers/viewport_controller.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/canvas/viewport/viewport_models.dart';
import 'package:inkdesk/canvas/views/page_template_painter.dart';
import 'package:inkdesk/diagnostics/input_diagnostics.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/controllers/ink_drawing_session.dart';
import 'package:inkdesk/ink/input/input_policy_filter.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/rendering/ink_painters.dart';
import 'package:inkdesk/ink/tools/ink_tool_settings.dart';
import 'package:inkdesk/settings/controllers/settings_controller.dart';
import 'package:inkdesk/settings/controllers/shortcut_controller.dart';
import 'package:inkdesk/ui/dialogs/text_box_editor_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// High-performance interactive desktop canvas supporting smooth pan,
/// cursor-centered zoom (wheel/pinch/shortcuts), continuous & single-page
/// layout modes, page rotation, and low-latency layered vector ink drawing.
class InteractiveCanvasViewport extends ConsumerStatefulWidget {
  /// Creates an [InteractiveCanvasViewport].
  const InteractiveCanvasViewport({
    required this.pages,
    this.pageOverlayBuilder,
    super.key,
  });

  /// Ordered document pages rendered on the canvas.
  final List<NotebookPage> pages;

  /// Optional per-page background overlay builder (e.g. PDFium background).
  final Widget Function(BuildContext context, NotebookPage page)?
      pageOverlayBuilder;

  @override
  ConsumerState<InteractiveCanvasViewport> createState() =>
      _InteractiveCanvasViewportState();
}

class _InteractiveCanvasViewportState
    extends ConsumerState<InteractiveCanvasViewport> {
  final ActiveStrokeBuffer _activeStrokeBuffer = ActiveStrokeBuffer();
  final InputPolicyFilter _policyFilter = InputPolicyFilter();
  late final InkDrawingSession _drawingSession;

  bool _isPanning = false;
  bool _isHoveringPage = false;
  double _pinchStartZoom = 1;
  Offset? _shapeDragStart;
  String? _shapeDragPageId;
  final List<InkPoint> _freeformShapeVertices = <InkPoint>[];

  bool _isDraggingSelection = false;
  bool _pendingTextEditOnTap = false;
  Offset? _dragStartPagePos;
  LaidOutPage? _dragSourceLaidOut;
  Offset? _dragStartWorldPos;
  Offset? _dragCurrentWorldPos;
  Rect? _dragStartBoundsLocal;

  @override
  void initState() {
    super.initState();
    _drawingSession = InkDrawingSession(
      activeStrokeBuffer: _activeStrokeBuffer,
      policyFilter: _policyFilter,
      idGenerator: ref.read(idGeneratorProvider),
    );
  }

  @override
  void dispose() {
    _activeStrokeBuffer.dispose();
    super.dispose();
  }

  bool get _isPrimaryModifierPressed {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight) ||
        keys.contains(LogicalKeyboardKey.metaLeft) ||
        keys.contains(LogicalKeyboardKey.metaRight);
  }

  bool get _isSpacePressed =>
      HardwareKeyboard.instance.logicalKeysPressed
          .contains(LogicalKeyboardKey.space);

  static PenButtonAction _resolveStylusBarrelAction(
    PointerEvent event,
    ShortcutState shortcuts,
  ) {
    final isStylus = event.kind == PointerDeviceKind.stylus ||
        event.kind == PointerDeviceKind.invertedStylus;
    if (!isStylus) {
      return PenButtonAction.none;
    }
    if ((event.buttons & kSecondaryStylusButton) != 0 &&
        shortcuts.secondaryBarrelAction != PenButtonAction.none) {
      return shortcuts.secondaryBarrelAction;
    }
    if ((event.buttons & kPrimaryStylusButton) != 0 &&
        shortcuts.primaryBarrelAction != PenButtonAction.none) {
      return shortcuts.primaryBarrelAction;
    }
    return PenButtonAction.none;
  }

  @override
  Widget build(BuildContext context) {
    final viewportState = ref.watch(viewportControllerProvider);
    final viewportController = ref.read(viewportControllerProvider.notifier);
    final workspace = ref.watch(workspaceControllerProvider);
    final workspaceController = ref.read(workspaceControllerProvider.notifier);
    final docController = ref.read(documentControllerProvider.notifier);
    final toolSettings = ref.watch(inkToolSettingsControllerProvider);
    final objectSettings = ref.watch(objectToolSettingsControllerProvider);
    final selectionState = ref.watch(selectionControllerProvider);
    final selectionController = ref.read(selectionControllerProvider.notifier);
    final activeDoc = ref.watch(documentControllerProvider).activeDocument;
    final stagedAssets = ref.watch(stagedImageAssetsProvider);
    final settings = ref.watch(settingsControllerProvider).settings;
    final shortcutState = ref.watch(shortcutControllerProvider);
    final stylusAdapter = ref.watch(stylusInputAdapterProvider);
    final diagnostics = ref.read(inputDiagnosticsProvider.notifier);
    final theme = Theme.of(context);

    final laidOutPages = CanvasViewportMath.layoutPages(
      widget.pages,
      viewMode: viewportState.viewMode,
      activePageIndex: workspace.currentPageIndex,
    );

    final canvasBg = theme.brightness == Brightness.dark
        ? const Color(0xFF0E1117)
        : const Color(0xFFE2E8F0);

    final isPanMode = workspace.activeTool == InkToolKind.pan || _isSpacePressed;
    final isDrawingTool = workspace.activeTool == InkToolKind.pen ||
        workspace.activeTool == InkToolKind.highlighter ||
        workspace.activeTool == InkToolKind.eraser;
    final cursor = _isPanning || _isDraggingSelection
        ? SystemMouseCursors.grabbing
        : isPanMode
            ? SystemMouseCursors.grab
            : (_isHoveringPage && isDrawingTool)
                ? SystemMouseCursors.none
                : SystemMouseCursors.basic;

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (!size.isEmpty && size != viewportState.viewportSize) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              viewportController.setViewportSize(size, widget.pages);
            }
          });
        }

        return MouseRegion(
          cursor: cursor,
          onExit: (_) {
            if (_isHoveringPage) {
              setState(() => _isHoveringPage = false);
            }
            _activeStrokeBuffer.clearHover();
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                if (_isPrimaryModifierPressed) {
                  final zoomFactor = math.pow(1.0018, -event.scrollDelta.dy);
                  viewportController.zoomAt(
                    viewportState.zoom * zoomFactor,
                    event.localPosition,
                    widget.pages,
                  );
                } else {
                  viewportController.panBy(-event.scrollDelta, widget.pages);
                }
              } else if (event is PointerScaleEvent) {
                viewportController.zoomAt(
                  viewportState.zoom * event.scale,
                  event.localPosition,
                  widget.pages,
                );
              }
            },
            onPointerPanZoomStart: (_) {
              _pinchStartZoom = viewportState.zoom;
            },
            onPointerPanZoomUpdate: (event) {
              if ((event.scale - 1.0).abs() > 0.001) {
                viewportController.zoomAt(
                  _pinchStartZoom * event.scale,
                  event.localPosition,
                  widget.pages,
                );
              }
              if (event.panDelta != Offset.zero) {
                viewportController.panBy(event.panDelta, widget.pages);
              }
            },
            onPointerDown: (event) {
              final barrelAction =
                  _resolveStylusBarrelAction(event, shortcutState);
              final isMiddleMouse = event.kind == PointerDeviceKind.mouse &&
                  (event.buttons & kMiddleMouseButton) != 0;
              final isTouchPanOnly =
                  event.kind == PointerDeviceKind.touch &&
                  settings.inputPolicy == InputPolicy.touchPanZoomOnly;
              if (isMiddleMouse ||
                  isPanMode ||
                  isTouchPanOnly ||
                  barrelAction == PenButtonAction.temporaryPan) {
                setState(() => _isPanning = true);
              }
            },
            onPointerMove: (event) {
              if (_isPanning && event.delta != Offset.zero) {
                viewportController.panBy(event.delta, widget.pages);
              }
            },
            onPointerUp: (_) {
              if (_isPanning) {
                setState(() => _isPanning = false);
              }
            },
            onPointerCancel: (_) {
              if (_isPanning) {
                setState(() => _isPanning = false);
              }
            },
            child: ExcludeSemantics(
              child: ClipRect(
                child: ColoredBox(
                color: canvasBg,
                child: Stack(
                  children: [
                    if (settings.showGrid)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _WorkspaceBackdropGridPainter(
                            zoom: viewportState.zoom,
                            panOffset: viewportState.panOffset,
                            isDark: theme.brightness == Brightness.dark,
                          ),
                        ),
                      ),
                    Transform(
                      transform: Matrix4.identity()
                        ..translateByDouble(
                          viewportState.panOffset.dx,
                          viewportState.panOffset.dy,
                          0,
                          1,
                        )
                        ..scaleByDouble(
                          viewportState.zoom,
                          viewportState.zoom,
                          1,
                          1,
                        ),
                      alignment: Alignment.topLeft,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          for (final laidOut in laidOutPages)
                            Positioned(
                              left: laidOut.worldRect.left,
                              top: laidOut.worldRect.top,
                              width: laidOut.worldRect.width,
                              height: laidOut.worldRect.height,
                              child: RepaintBoundary(
                                child: _PageSurface(
                                  page: laidOut.page,
                                  zoom: viewportState.zoom,
                                  isActive: laidOut.page.index ==
                                      workspace.currentPageIndex,
                                  showShadow: settings.showPageShadows,
                                  activeStrokeBuffer: _activeStrokeBuffer,
                                  selectionState: selectionState,
                                  stagedAssets: stagedAssets,
                                  projectPath: activeDoc?.projectPath,
                                  backgroundOverlay: widget.pageOverlayBuilder
                                      ?.call(context, laidOut.page),
                                  onSecondaryTapDown: (details) async {
                                    if (details.kind ==
                                            PointerDeviceKind.stylus &&
                                        shortcutState.primaryBarrelAction !=
                                            PenButtonAction.none) {
                                      return;
                                    }
                                    await _showPageContextMenu(
                                      context: context,
                                      globalPosition: details.globalPosition,
                                      page: laidOut.page,
                                      selectionController: selectionController,
                                      hasSelection: selectionState.hasSelection,
                                      hasClipboard:
                                          selectionState.clipboard.isNotEmpty,
                                    );
                                  },
                                  onPointerDown: (event) {
                                    final barrelAction =
                                        _resolveStylusBarrelAction(
                                      event,
                                      shortcutState,
                                    );
                                    final isMousePanOrContext =
                                        event.kind == PointerDeviceKind.mouse &&
                                            ((event.buttons &
                                                        kMiddleMouseButton) !=
                                                    0 ||
                                                (event.buttons &
                                                        kSecondaryMouseButton) !=
                                                    0);
                                    if (_isPanning ||
                                        isPanMode ||
                                        isMousePanOrContext ||
                                        barrelAction ==
                                            PenButtonAction.temporaryPan) {
                                      return;
                                    }
                                    final effectiveTool = barrelAction ==
                                            PenButtonAction.temporaryEraser
                                        ? InkToolKind.eraser
                                        : workspace.activeTool;

                                    void beginSelectionDrag({
                                      required bool pendingTextEdit,
                                    }) {
                                      _activeStrokeBuffer.clearHover();
                                      final sel = ref.read(
                                        selectionControllerProvider,
                                      );
                                      Rect? startBounds;
                                      if (sel.selectedPageId ==
                                              laidOut.page.id &&
                                          sel.selectedIds.isNotEmpty) {
                                        final objs = laidOut.page.annotations
                                            .where(
                                              (a) =>
                                                  sel.selectedIds.contains(a.id),
                                            )
                                            .toList();
                                        if (objs.isNotEmpty) {
                                          startBounds = AnnotationTransformMath
                                              .computeSelectionBounds(objs);
                                        }
                                      }
                                      final worldPos = _globalToWorld(
                                        event.position,
                                        viewportState,
                                      );
                                      setState(() {
                                        _isDraggingSelection = true;
                                        _pendingTextEditOnTap = pendingTextEdit;
                                        _dragSourceLaidOut = laidOut;
                                        _dragStartPagePos = event.localPosition;
                                        _dragStartWorldPos = worldPos;
                                        _dragCurrentWorldPos = worldPos;
                                        _dragStartBoundsLocal = startBounds;
                                      });
                                    }

                                    if (effectiveTool == InkToolKind.select) {
                                      final shift = HardwareKeyboard
                                              .instance.logicalKeysPressed
                                              .contains(
                                            LogicalKeyboardKey.shiftLeft,
                                          ) ||
                                          HardwareKeyboard
                                              .instance.logicalKeysPressed
                                              .contains(
                                            LogicalKeyboardKey.shiftRight,
                                          );
                                      workspaceController.setCurrentPageIndex(
                                        laidOut.page.index,
                                      );
                                      selectionController.handlePointerDown(
                                        laidOut.page,
                                        event.localPosition,
                                        additive: shift,
                                      );
                                      beginSelectionDrag(pendingTextEdit: false);
                                      return;
                                    }

                                    // Allow dragging existing text boxes directly
                                    // in Text tool; tapping without drag edits it.
                                    if (effectiveTool == InkToolKind.text) {
                                      workspaceController.setCurrentPageIndex(
                                        laidOut.page.index,
                                      );
                                      final hit = AnnotationTransformMath
                                          .hitTestTopmost(
                                        laidOut.page.annotations,
                                        event.localPosition,
                                      );
                                      if (hit is TextAnnotation &&
                                          selectionController
                                              .tryStartDirectDrag(
                                            laidOut.page,
                                            event.localPosition,
                                          )) {
                                        beginSelectionDrag(
                                          pendingTextEdit: true,
                                        );
                                        return;
                                      }
                                      _activeStrokeBuffer.clearHover();
                                      unawaited(
                                        _handleTextTap(
                                          context: context,
                                          page: laidOut.page,
                                          pagePos: event.localPosition,
                                          objectSettings: objectSettings,
                                          docController: docController,
                                        ),
                                      );
                                      return;
                                    }

                                    // Under Pen Only mode, clicking an existing
                                    // text, image, shape, or written stroke with
                                    // mouse lets the user drag & drop it anywhere.
                                    final allowDirectMouseDrag =
                                        settings.inputPolicy ==
                                                InputPolicy.penOnly &&
                                            event.kind ==
                                                PointerDeviceKind.mouse &&
                                            (effectiveTool == InkToolKind.pen ||
                                                effectiveTool ==
                                                    InkToolKind.highlighter ||
                                                effectiveTool ==
                                                    InkToolKind.shape);
                                    if (allowDirectMouseDrag &&
                                        selectionController.tryStartDirectDrag(
                                          laidOut.page,
                                          event.localPosition,
                                        )) {
                                      workspaceController.setCurrentPageIndex(
                                        laidOut.page.index,
                                      );
                                      beginSelectionDrag(
                                        pendingTextEdit: false,
                                      );
                                      return;
                                    }

                                    if (effectiveTool == InkToolKind.shape) {
                                      _activeStrokeBuffer.clearHover();
                                      workspaceController.setCurrentPageIndex(
                                        laidOut.page.index,
                                      );
                                      _shapeDragStart = event.localPosition;
                                      _shapeDragPageId = laidOut.page.id;
                                      _freeformShapeVertices
                                        ..clear()
                                        ..add(
                                          InkPoint(
                                            x: event.localPosition.dx,
                                            y: event.localPosition.dy,
                                            pressure: 0.5,
                                            timestampMicros:
                                                event.timeStamp.inMicroseconds,
                                            pointerKind: PointerKind.mouse,
                                          ),
                                        );
                                      return;
                                    }
                                    final sample =
                                        stylusAdapter.fromPointerEvent(event);
                                    workspaceController
                                      ..recordPointerKind(sample.pointerKind)
                                      ..setCurrentPageIndex(laidOut.page.index);
                                    final result =
                                        _drawingSession.handlePointerDown(
                                      pointerId: event.pointer,
                                      page: laidOut.page,
                                      pageLocalPosition: event.localPosition,
                                      sample: sample,
                                      activeTool: effectiveTool,
                                      toolSettings: toolSettings,
                                      inputPolicy: settings.inputPolicy,
                                      palmRejectionEnabled:
                                          settings.palmRejectionEnabled,
                                      onEraseBatchStep: (pageId, erased) {
                                        docController.previewEraseAnnotations(
                                          pageId,
                                          erased
                                              .map((e) => e.annotation.id)
                                              .toList(),
                                        );
                                      },
                                    );
                                    diagnostics.recordSample(
                                      sample,
                                      adapterName: stylusAdapter.adapterName,
                                      supportsEnhancedTelemetry: stylusAdapter
                                          .supportsEnhancedTelemetry,
                                      activeStrokePoints:
                                          _drawingSession.activePointCount,
                                      wasPalmRejected: result.wasPalmRejected,
                                    );
                                  },
                                  onPointerMove: (event) {
                                    if (_isPanning) {
                                      return;
                                    }
                                    if (_isDraggingSelection) {
                                      final worldPos = _globalToWorld(
                                        event.position,
                                        viewportState,
                                      );
                                      if (worldPos != null) {
                                        setState(
                                          () => _dragCurrentWorldPos = worldPos,
                                        );
                                      }
                                      selectionController.handlePointerMove(
                                        laidOut.page,
                                        event.localPosition,
                                      );
                                      return;
                                    }
                                    if (workspace.activeTool ==
                                            InkToolKind.shape &&
                                        _shapeDragStart != null &&
                                        _shapeDragPageId == laidOut.page.id) {
                                      if (objectSettings.shapeKind ==
                                          ShapeKind.freeform) {
                                        _freeformShapeVertices.add(
                                          InkPoint(
                                            x: event.localPosition.dx,
                                            y: event.localPosition.dy,
                                            pressure: 0.5,
                                            timestampMicros:
                                                event.timeStamp.inMicroseconds,
                                            pointerKind: PointerKind.mouse,
                                          ),
                                        );
                                      }
                                      final preview = _buildShapeFromDrag(
                                        id: 'preview',
                                        page: laidOut.page,
                                        start: _shapeDragStart!,
                                        end: event.localPosition,
                                        settings: objectSettings,
                                        freeformVertices: _freeformShapeVertices,
                                      );
                                      _activeStrokeBuffer.updatePreviewShape(
                                        pageId: laidOut.page.id,
                                        shape: preview,
                                      );
                                      return;
                                    }
                                    final sample =
                                        stylusAdapter.fromPointerEvent(event);
                                    _drawingSession.handlePointerMove(
                                      pointerId: event.pointer,
                                      page: laidOut.page,
                                      pageLocalPosition: event.localPosition,
                                      sample: sample,
                                      toolSettings: toolSettings,
                                      onEraseBatchStep: (pageId, erased) {
                                        docController.previewEraseAnnotations(
                                          pageId,
                                          erased
                                              .map((e) => e.annotation.id)
                                              .toList(),
                                        );
                                      },
                                    );
                                    diagnostics.recordSample(
                                      sample,
                                      adapterName: stylusAdapter.adapterName,
                                      supportsEnhancedTelemetry: stylusAdapter
                                          .supportsEnhancedTelemetry,
                                      activeStrokePoints:
                                          _drawingSession.activePointCount,
                                      wasPalmRejected: false,
                                    );
                                  },
                                  onPointerUp: (event) {
                                    if (_isDraggingSelection) {
                                      final wasPendingTextTap =
                                          _pendingTextEditOnTap;
                                      final startLocal = _dragStartPagePos;
                                      final sourceLaidOut = _dragSourceLaidOut;
                                      final startWorld = _dragStartWorldPos;
                                      final currentWorld =
                                          _globalToWorld(
                                            event.position,
                                            viewportState,
                                          ) ??
                                          _dragCurrentWorldPos;
                                      final startBoundsLocal =
                                          _dragStartBoundsLocal;
                                      final activeHandle = ref
                                          .read(selectionControllerProvider)
                                          .activeHandle;

                                      setState(() {
                                        _isDraggingSelection = false;
                                        _pendingTextEditOnTap = false;
                                        _dragStartPagePos = null;
                                        _dragSourceLaidOut = null;
                                        _dragStartWorldPos = null;
                                        _dragCurrentWorldPos = null;
                                        _dragStartBoundsLocal = null;
                                      });

                                      if (wasPendingTextTap &&
                                          startLocal != null &&
                                          (event.localPosition - startLocal)
                                                  .distance <
                                              5) {
                                        selectionController
                                            .handlePointerUp(laidOut.page);
                                        unawaited(
                                          _handleTextTap(
                                            context: context,
                                            page: laidOut.page,
                                            pagePos: event.localPosition,
                                            objectSettings: objectSettings,
                                            docController: docController,
                                          ),
                                        );
                                        return;
                                      }

                                      if (activeHandle ==
                                              SelectionHandle.move &&
                                          sourceLaidOut != null &&
                                          startWorld != null &&
                                          currentWorld != null &&
                                          startBoundsLocal != null) {
                                        final targetLaidOut =
                                            _findTargetLaidOutPage(
                                          laidOutPages,
                                          currentWorld,
                                        );
                                        if (targetLaidOut != null &&
                                            targetLaidOut.page.id !=
                                                sourceLaidOut.page.id) {
                                          final worldDelta =
                                              currentWorld - startWorld;
                                          final sourceStartWorld =
                                              _pageLocalToWorld(
                                            sourceLaidOut,
                                            startBoundsLocal.topLeft,
                                          );
                                          final droppedWorld =
                                              sourceStartWorld + worldDelta;
                                          final targetLocal = _worldToPageLocal(
                                            targetLaidOut,
                                            droppedWorld,
                                          );
                                          final clampedTargetLocal = Offset(
                                            targetLocal.dx.clamp(
                                              0,
                                              math.max(
                                                0,
                                                targetLaidOut.page.width - 12,
                                              ),
                                            ),
                                            targetLocal.dy.clamp(
                                              0,
                                              math.max(
                                                0,
                                                targetLaidOut.page.height - 12,
                                              ),
                                            ),
                                          );
                                          selectionController
                                              .commitCrossPageMove(
                                            sourcePage: sourceLaidOut.page,
                                            targetPage: targetLaidOut.page,
                                            pageLocalDelta: clampedTargetLocal -
                                                startBoundsLocal.topLeft,
                                          );
                                          return;
                                        }
                                      }

                                      selectionController
                                          .handlePointerUp(laidOut.page);
                                      return;
                                    }
                                    if (workspace.activeTool ==
                                            InkToolKind.shape &&
                                        _shapeDragStart != null &&
                                        _shapeDragPageId == laidOut.page.id) {
                                      final start = _shapeDragStart!;
                                      _shapeDragStart = null;
                                      _shapeDragPageId = null;
                                      _activeStrokeBuffer.clear();
                                      final end = event.localPosition;
                                      if ((end - start).distance >= 6) {
                                        final shape = _buildShapeFromDrag(
                                          id: ref
                                              .read(idGeneratorProvider)
                                              .nextId(),
                                          page: laidOut.page,
                                          start: start,
                                          end: end,
                                          settings: objectSettings,
                                          freeformVertices:
                                              _freeformShapeVertices,
                                        );
                                        docController.insertAnnotations(
                                          description:
                                              'Add ${shape.shapeKind.name}',
                                          pageId: laidOut.page.id,
                                          annotations: <AnnotationObject>[
                                            shape,
                                          ],
                                        );
                                      }
                                      _freeformShapeVertices.clear();
                                      return;
                                    }
                                    final sample =
                                        stylusAdapter.fromPointerEvent(event);
                                    _drawingSession.handlePointerUp(
                                      pointerId: event.pointer,
                                      page: laidOut.page,
                                      onCommitStroke:
                                          docController.commitStroke,
                                      onCommitEraseBatch:
                                          docController.commitEraseBatch,
                                    );
                                    diagnostics.recordSample(
                                      sample,
                                      adapterName: stylusAdapter.adapterName,
                                      supportsEnhancedTelemetry: stylusAdapter
                                          .supportsEnhancedTelemetry,
                                      activeStrokePoints: 0,
                                      wasPalmRejected: false,
                                    );
                                  },
                                  onPointerHover: (event) {
                                    if (!_isHoveringPage) {
                                      setState(() => _isHoveringPage = true);
                                    }
                                    final sample =
                                        stylusAdapter.fromPointerEvent(event);
                                    final barrelAction =
                                        _resolveStylusBarrelAction(
                                      event,
                                      shortcutState,
                                    );
                                    final hoverTool = barrelAction ==
                                            PenButtonAction.temporaryEraser
                                        ? InkToolKind.eraser
                                        : workspace.activeTool;
                                    _drawingSession.handleHover(
                                      page: laidOut.page,
                                      pageLocalPosition: event.localPosition,
                                      sample: sample,
                                      activeTool: hoverTool,
                                      toolSettings: toolSettings,
                                      inputPolicy: settings.inputPolicy,
                                      palmRejectionEnabled:
                                          settings.palmRejectionEnabled,
                                    );
                                  },
                                  onPointerCancel: (event) {
                                    if (_isDraggingSelection) {
                                      setState(() {
                                        _isDraggingSelection = false;
                                        _pendingTextEditOnTap = false;
                                        _dragStartPagePos = null;
                                        _dragSourceLaidOut = null;
                                        _dragStartWorldPos = null;
                                        _dragCurrentWorldPos = null;
                                        _dragStartBoundsLocal = null;
                                      });
                                      selectionController
                                          .handlePointerUp(laidOut.page);
                                    }
                                    _drawingSession.handlePointerCancel(
                                      event.pointer,
                                    );
                                  },
                                ),
                              ),
                            ),
                          if (_isDraggingSelection &&
                              _dragSourceLaidOut != null &&
                              _dragStartWorldPos != null &&
                              _dragCurrentWorldPos != null &&
                              _dragStartBoundsLocal != null &&
                              selectionState.activeHandle ==
                                  SelectionHandle.move)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _CrossPageDragOverlayPainter(
                                    sourceLaidOut: _dragSourceLaidOut!,
                                    startBoundsLocal: _dragStartBoundsLocal!,
                                    worldDelta: _dragCurrentWorldPos! -
                                        _dragStartWorldPos!,
                                    zoom: viewportState.zoom,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ),
          ),
        );
      },
    );
  }
  Offset? _globalToWorld(
    Offset globalPosition,
    ViewportState viewportState,
  ) {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) {
      return null;
    }
    final localViewport = renderObject.globalToLocal(globalPosition);
    return CanvasViewportMath.viewportToWorld(
      viewportPoint: localViewport,
      panOffset: viewportState.panOffset,
      zoom: viewportState.zoom,
    );
  }

  static LaidOutPage? _findTargetLaidOutPage(
    List<LaidOutPage> laidOutPages,
    Offset worldPos,
  ) {
    for (final lp in laidOutPages) {
      if (lp.worldRect.contains(worldPos)) {
        return lp;
      }
    }
    if (laidOutPages.isEmpty) {
      return null;
    }
    LaidOutPage? nearest;
    var bestDist = double.infinity;
    for (final lp in laidOutPages) {
      final dx = worldPos.dx < lp.worldRect.left
          ? lp.worldRect.left - worldPos.dx
          : worldPos.dx > lp.worldRect.right
              ? worldPos.dx - lp.worldRect.right
              : 0.0;
      final dy = worldPos.dy < lp.worldRect.top
          ? lp.worldRect.top - worldPos.dy
          : worldPos.dy > lp.worldRect.bottom
              ? worldPos.dy - lp.worldRect.bottom
              : 0.0;
      final dist = dx * dx + dy * dy;
      if (dist < bestDist) {
        bestDist = dist;
        nearest = lp;
      }
    }
    return nearest;
  }

  static Offset _pageLocalToWorld(LaidOutPage laidOut, Offset pageLocal) {
    final page = laidOut.page;
    final rotatedOffset = switch (page.rotation) {
      PageRotation.deg0 => pageLocal,
      PageRotation.deg90 => Offset(page.height - pageLocal.dy, pageLocal.dx),
      PageRotation.deg180 =>
        Offset(page.width - pageLocal.dx, page.height - pageLocal.dy),
      PageRotation.deg270 => Offset(pageLocal.dy, page.width - pageLocal.dx),
    };
    return laidOut.worldRect.topLeft + rotatedOffset;
  }

  static Offset _worldToPageLocal(LaidOutPage laidOut, Offset worldPos) {
    final localInRotated = worldPos - laidOut.worldRect.topLeft;
    final page = laidOut.page;
    return switch (page.rotation) {
      PageRotation.deg0 => localInRotated,
      PageRotation.deg90 =>
        Offset(localInRotated.dy, page.height - localInRotated.dx),
      PageRotation.deg180 => Offset(
          page.width - localInRotated.dx,
          page.height - localInRotated.dy,
        ),
      PageRotation.deg270 =>
        Offset(page.width - localInRotated.dy, localInRotated.dx),
    };
  }

  static ShapeAnnotation _buildShapeFromDrag({
    required String id,
    required NotebookPage page,
    required Offset start,
    required Offset end,
    required ObjectToolSettingsState settings,
    required List<InkPoint> freeformVertices,
  }) {
    final now = DateTime.now().toUtc();
    final nextZ = page.annotations.isEmpty
        ? 0
        : page.annotations.map((a) => a.zOrder).reduce(math.max) + 1;
    final bounds = Rect.fromPoints(start, end);
    final vertices = switch (settings.shapeKind) {
      ShapeKind.line || ShapeKind.arrow => <InkPoint>[
          InkPoint(
            x: start.dx,
            y: start.dy,
            pressure: 0.5,
            timestampMicros: 0,
            pointerKind: PointerKind.mouse,
          ),
          InkPoint(
            x: end.dx,
            y: end.dy,
            pressure: 0.5,
            timestampMicros: 1,
            pointerKind: PointerKind.mouse,
          ),
        ],
      ShapeKind.freeform => List<InkPoint>.unmodifiable(freeformVertices),
      _ => const <InkPoint>[],
    };

    return ShapeAnnotation(
      id: id,
      pageId: page.id,
      zOrder: nextZ,
      bounds: bounds,
      opacity: settings.shapeOpacity,
      createdAt: now,
      updatedAt: now,
      shapeKind: settings.shapeKind,
      strokeColorValue: settings.shapeStrokeColorValue,
      strokeWidth: settings.shapeStrokeWidth,
      fillColorValue: settings.shapeFillColorValue,
      fillOpacity: settings.shapeFillOpacity,
      vertices: vertices,
    );
  }

  Future<void> _handleTextTap({
    required BuildContext context,
    required NotebookPage page,
    required Offset pagePos,
    required ObjectToolSettingsState objectSettings,
    required DocumentController docController,
  }) async {
    final hit = AnnotationTransformMath.hitTestTopmost(page.annotations, pagePos);
    if (hit is TextAnnotation) {
      final edited = await TextBoxEditorDialog.show(
        context,
        initialText: hit.text,
        initialFontSize: hit.fontSize,
        initialColorValue: hit.colorValue,
        initialAlignment: hit.alignment,
        initialBold: hit.isBold,
        initialItalic: hit.isItalic,
        initialUnderline: hit.isUnderline,
      );
      if (edited == null) {
        return;
      }
      final updated = hit.copyWith(
        text: edited.text,
        fontSize: edited.fontSize,
        colorValue: edited.colorValue,
        alignment: edited.alignment,
        isBold: edited.isBold,
        isItalic: edited.isItalic,
        isUnderline: edited.isUnderline,
        updatedAt: DateTime.now().toUtc(),
      );
      final nextList = <AnnotationObject>[
        for (final obj in page.annotations)
          if (obj.id == hit.id) updated else obj,
      ];
      docController.replacePageAnnotations(
        description: 'Edit text box',
        pageId: page.id,
        beforeAnnotations: page.annotations,
        afterAnnotations: nextList,
      );
      return;
    }

    final created = await TextBoxEditorDialog.show(
      context,
      initialFontSize: objectSettings.textFontSize,
      initialColorValue: objectSettings.textColorValue,
      initialAlignment: objectSettings.textAlignment,
      initialBold: objectSettings.textBold,
      initialItalic: objectSettings.textItalic,
      initialUnderline: objectSettings.textUnderline,
    );
    if (created == null) {
      return;
    }

    final now = DateTime.now().toUtc();
    final nextZ = page.annotations.isEmpty
        ? 0
        : page.annotations.map((a) => a.zOrder).reduce(math.max) + 1;
    final boxWidth = math.min<double>(240, page.width - pagePos.dx - 12)
        .clamp(120.0, 320.0);
    final newText = TextAnnotation(
      id: ref.read(idGeneratorProvider).nextId(),
      pageId: page.id,
      zOrder: nextZ,
      bounds: Rect.fromLTWH(pagePos.dx, pagePos.dy, boxWidth, 84),
      opacity: 1,
      createdAt: now,
      updatedAt: now,
      text: created.text,
      fontFamily: objectSettings.textFontFamily,
      fontSize: created.fontSize,
      colorValue: created.colorValue,
      backgroundColorValue: objectSettings.textBackgroundColorValue,
      alignment: created.alignment,
      isBold: created.isBold,
      isItalic: created.isItalic,
      isUnderline: created.isUnderline,
    );
    docController.insertAnnotations(
      description: 'Add text box',
      pageId: page.id,
      annotations: <AnnotationObject>[newText],
    );
  }

  Future<void> _showPageContextMenu({
    required BuildContext context,
    required Offset globalPosition,
    required NotebookPage page,
    required SelectionController selectionController,
    required bool hasSelection,
    required bool hasClipboard,
  }) async {
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        globalPosition.dx,
        globalPosition.dy,
      ),
      items: <PopupMenuEntry<String>>[
        if (hasSelection) ...[
          const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
          const PopupMenuItem(value: 'copy', child: Text('Copy')),
          const PopupMenuItem(value: 'cut', child: Text('Cut')),
          const PopupMenuDivider(),
          const PopupMenuItem(value: 'front', child: Text('Bring to Front')),
          const PopupMenuItem(value: 'back', child: Text('Send to Back')),
          const PopupMenuItem(value: 'group', child: Text('Group')),
          const PopupMenuItem(value: 'ungroup', child: Text('Ungroup')),
          const PopupMenuDivider(),
          const PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
        if (hasClipboard)
          const PopupMenuItem(value: 'paste', child: Text('Paste')),
        const PopupMenuItem(value: 'selectAll', child: Text('Select All')),
      ],
    );

    switch (action) {
      case 'duplicate':
        selectionController.duplicateSelected();
      case 'copy':
        selectionController.copySelected();
      case 'cut':
        selectionController.cutSelected();
      case 'paste':
        selectionController.pasteOntoPage(page);
      case 'front':
        selectionController.bringToFront();
      case 'back':
        selectionController.sendToBack();
      case 'group':
        selectionController.groupSelected();
      case 'ungroup':
        selectionController.ungroupSelected();
      case 'delete':
        selectionController.deleteSelected();
      case 'selectAll':
        selectionController.selectAllOnPage(page);
    }
  }
}

class _PageSurface extends StatelessWidget {
  const _PageSurface({
    required this.page,
    required this.zoom,
    required this.isActive,
    required this.showShadow,
    required this.activeStrokeBuffer,
    required this.selectionState,
    required this.stagedAssets,
    required this.projectPath,
    required this.onSecondaryTapDown,
    required this.onPointerDown,
    required this.onPointerMove,
    required this.onPointerUp,
    required this.onPointerHover,
    required this.onPointerCancel,
    this.backgroundOverlay,
  });

  final NotebookPage page;
  final double zoom;
  final bool isActive;
  final bool showShadow;
  final ActiveStrokeBuffer activeStrokeBuffer;
  final SelectionState selectionState;
  final StagedImageAssets stagedAssets;
  final String? projectPath;
  final GestureTapDownCallback onSecondaryTapDown;
  final Widget? backgroundOverlay;
  final PointerDownEventListener onPointerDown;
  final PointerMoveEventListener onPointerMove;
  final PointerUpEventListener onPointerUp;
  final PointerHoverEventListener onPointerHover;
  final PointerCancelEventListener onPointerCancel;

  @override
  Widget build(BuildContext context) {
    final quarterTurns = page.rotation.degrees ~/ 90;
    final primary = Theme.of(context).colorScheme.primary;

    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: showShadow
            ? const [
                BoxShadow(
                  color: Color(0x28000000),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ]
            : null,
        border: isActive
            ? Border.all(
                color: primary.withValues(alpha: 0.55),
                width: 1.5,
              )
            : Border.all(
                color: const Color(0x3364748B),
                width: 0.75,
              ),
      ),
      child: RotatedBox(
        quarterTurns: quarterTurns,
        child: SizedBox(
          width: page.width,
          height: page.height,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onSecondaryTapDown: onSecondaryTapDown,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: onPointerDown,
              onPointerMove: onPointerMove,
              onPointerUp: onPointerUp,
              onPointerHover: onPointerHover,
              onPointerCancel: onPointerCancel,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: PageTemplatePainter(page: page),
                    ),
                  ),
                  ?backgroundOverlay,
                  PageImageLayer(
                    annotations: page.annotations,
                    stagedAssets: stagedAssets,
                    projectPath: projectPath,
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: CompletedAnnotationsPainter(
                        annotations: page.annotations,
                      ),
                    ),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: SelectionOverlayPainter(
                        pageId: page.id,
                        annotations: page.annotations,
                        selectionState: selectionState,
                        zoom: zoom,
                      ),
                    ),
                  ),
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: ActiveStrokeOverlayPainter(
                        pageId: page.id,
                        buffer: activeStrokeBuffer,
                        zoom: zoom,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkspaceBackdropGridPainter extends CustomPainter {
  const _WorkspaceBackdropGridPainter({
    required this.zoom,
    required this.panOffset,
    required this.isDark,
  });

  final double zoom;
  final Offset panOffset;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final step = (32 * zoom).clamp(16.0, 128.0);
    final paint = Paint()
      ..color = isDark ? const Color(0x14FFFFFF) : const Color(0x140F172A)
      ..strokeWidth = 1;

    final startX = panOffset.dx % step;
    final startY = panOffset.dy % step;

    for (var x = startX; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = startY; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WorkspaceBackdropGridPainter oldDelegate) {
    return oldDelegate.zoom != zoom ||
        oldDelegate.panOffset != panOffset ||
        oldDelegate.isDark != isDark;
  }
}

class _CrossPageDragOverlayPainter extends CustomPainter {
  const _CrossPageDragOverlayPainter({
    required this.sourceLaidOut,
    required this.startBoundsLocal,
    required this.worldDelta,
    required this.zoom,
  });

  final LaidOutPage sourceLaidOut;
  final Rect startBoundsLocal;
  final Offset worldDelta;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final topLeftWorld =
        _InteractiveCanvasViewportState._pageLocalToWorld(
              sourceLaidOut,
              startBoundsLocal.topLeft,
            ) +
            worldDelta;
    final bottomRightWorld =
        _InteractiveCanvasViewportState._pageLocalToWorld(
              sourceLaidOut,
              startBoundsLocal.bottomRight,
            ) +
            worldDelta;
    final worldRect = Rect.fromPoints(topLeftWorld, bottomRightWorld);
    if (sourceLaidOut.worldRect.overlaps(worldRect)) {
      return;
    }
    final invScale = (1 / zoom).clamp(0.25, 2.0);
    canvas
      ..drawRect(
        worldRect,
        Paint()
          ..color = const Color(0x222563EB)
          ..style = PaintingStyle.fill,
      )
      ..drawRect(
        worldRect,
        Paint()
          ..color = const Color(0xFF2563EB)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6 * invScale,
      );
  }

  @override
  bool shouldRepaint(covariant _CrossPageDragOverlayPainter oldDelegate) {
    return oldDelegate.sourceLaidOut != sourceLaidOut ||
        oldDelegate.startBoundsLocal != startBoundsLocal ||
        oldDelegate.worldDelta != worldDelta ||
        oldDelegate.zoom != zoom;
  }
}
