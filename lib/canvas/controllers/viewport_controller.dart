import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/canvas/viewport/viewport_models.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/documents/models/document_models.dart';

/// Immutable camera state for the interactive document canvas.
@immutable
final class ViewportState {
  /// Creates a [ViewportState].
  const ViewportState({
    this.zoom = AppConstants.defaultZoom,
    this.panOffset = const Offset(48, 32),
    this.viewMode = CanvasViewMode.continuousVertical,
    this.viewportSize = const Size(1024, 768),
    this.hasInitializedCamera = false,
  });

  /// Active scale factor (`0.10` to `8.00`).
  final double zoom;

  /// Pan translation in viewport logical pixels.
  final Offset panOffset;

  /// Continuous vertical scroll or single-page mode.
  final CanvasViewMode viewMode;

  /// Latest measured viewport size.
  final Size viewportSize;

  /// Whether the initial page-centering camera pass has run for the document.
  final bool hasInitializedCamera;

  /// Returns a copy with overridden properties.
  ViewportState copyWith({
    double? zoom,
    Offset? panOffset,
    CanvasViewMode? viewMode,
    Size? viewportSize,
    bool? hasInitializedCamera,
  }) {
    return ViewportState(
      zoom: zoom ?? this.zoom,
      panOffset: panOffset ?? this.panOffset,
      viewMode: viewMode ?? this.viewMode,
      viewportSize: viewportSize ?? this.viewportSize,
      hasInitializedCamera: hasInitializedCamera ?? this.hasInitializedCamera,
    );
  }
}

/// Riverpod controller driving pan, cursor-centered zoom, fit modes, and
/// page navigation on the document canvas.
final class ViewportController extends Notifier<ViewportState> {
  @override
  ViewportState build() => const ViewportState();

  WorkspaceController get _workspace =>
      ref.read(workspaceControllerProvider.notifier);

  /// Updates the measured viewport dimensions and centers page 0 on first layout.
  void setViewportSize(Size size, List<NotebookPage> pages) {
    if (size.isEmpty) {
      return;
    }
    final sizeChanged = state.viewportSize != size;
    if (!sizeChanged && state.hasInitializedCamera) {
      return;
    }
    state = state.copyWith(viewportSize: size);
    if (!state.hasInitializedCamera && pages.isNotEmpty) {
      fitWidth(pages, 0);
      state = state.copyWith(hasInitializedCamera: true);
    }
  }

  /// Resets camera initialization when switching documents.
  void resetForNewDocument(List<NotebookPage> pages) {
    state = state.copyWith(hasInitializedCamera: false);
    if (!state.viewportSize.isEmpty && pages.isNotEmpty) {
      fitWidth(pages, 0);
      state = state.copyWith(hasInitializedCamera: true);
    }
  }

  /// Translates the viewport by [deltaPx] and updates active page indicator.
  void panBy(Offset deltaPx, List<NotebookPage> pages) {
    final nextPan = state.panOffset + deltaPx;
    state = state.copyWith(panOffset: nextPan);
    _syncActivePageFromCamera(pages);
  }

  /// Zooms to [targetZoom] anchored around [focalViewportPoint].
  void zoomAt(
    double targetZoom,
    Offset focalViewportPoint,
    List<NotebookPage> pages,
  ) {
    final result = CanvasViewportMath.zoomAroundFocalPoint(
      currentZoom: state.zoom,
      targetZoom: targetZoom,
      currentPanOffset: state.panOffset,
      focalViewportPoint: focalViewportPoint,
    );
    state = state.copyWith(
      zoom: result.zoom,
      panOffset: result.panOffset,
    );
    _workspace.setZoom(result.zoom);
    _syncActivePageFromCamera(pages);
  }

  /// Steps zoom in around the viewport center (or [focalPoint] if provided).
  void zoomIn(List<NotebookPage> pages, [Offset? focalPoint]) {
    final anchor = focalPoint ?? state.viewportSize.center(Offset.zero);
    zoomAt(state.zoom * 1.25, anchor, pages);
  }

  /// Steps zoom out around the viewport center (or [focalPoint] if provided).
  void zoomOut(List<NotebookPage> pages, [Offset? focalPoint]) {
    final anchor = focalPoint ?? state.viewportSize.center(Offset.zero);
    zoomAt(state.zoom / 1.25, anchor, pages);
  }

  /// Resets zoom to 100% around viewport center.
  void actualSize(List<NotebookPage> pages, [Offset? focalPoint]) {
    final anchor = focalPoint ?? state.viewportSize.center(Offset.zero);
    zoomAt(AppConstants.defaultZoom, anchor, pages);
  }

  /// Fits the page at [pageIndex] horizontally within the viewport.
  void fitWidth(List<NotebookPage> pages, int pageIndex) {
    if (pages.isEmpty || state.viewportSize.isEmpty) {
      return;
    }
    final safeIndex = pageIndex.clamp(0, pages.length - 1);
    final zoom = CanvasViewportMath.fitWidthZoom(
      page: pages[safeIndex],
      viewportSize: state.viewportSize,
    );
    final laidOut = CanvasViewportMath.layoutPages(
      pages,
      viewMode: state.viewMode,
      activePageIndex: safeIndex,
    );
    final targetRect = state.viewMode == CanvasViewMode.singlePage
        ? laidOut.first.worldRect
        : laidOut[safeIndex].worldRect;
    final pan = CanvasViewportMath.centerPageRect(
      pageRect: targetRect,
      viewportSize: state.viewportSize,
      zoom: zoom,
    );
    state = state.copyWith(zoom: zoom, panOffset: pan);
    _workspace.setZoom(zoom);
  }

  /// Fits the entire page at [pageIndex] inside the viewport.
  void fitPage(List<NotebookPage> pages, int pageIndex) {
    if (pages.isEmpty || state.viewportSize.isEmpty) {
      return;
    }
    final safeIndex = pageIndex.clamp(0, pages.length - 1);
    final zoom = CanvasViewportMath.fitPageZoom(
      page: pages[safeIndex],
      viewportSize: state.viewportSize,
    );
    final laidOut = CanvasViewportMath.layoutPages(
      pages,
      viewMode: state.viewMode,
      activePageIndex: safeIndex,
    );
    final targetRect = state.viewMode == CanvasViewMode.singlePage
        ? laidOut.first.worldRect
        : laidOut[safeIndex].worldRect;
    final pan = CanvasViewportMath.centerPageRect(
      pageRect: targetRect,
      viewportSize: state.viewportSize,
      zoom: zoom,
    );
    state = state.copyWith(zoom: zoom, panOffset: pan);
    _workspace.setZoom(zoom);
  }

  /// Scrolls or switches the camera to display [pageIndex].
  void goToPage(List<NotebookPage> pages, int pageIndex) {
    if (pages.isEmpty) {
      return;
    }
    final safeIndex = pageIndex.clamp(0, pages.length - 1);
    _workspace.setCurrentPageIndex(safeIndex);

    if (state.viewportSize.isEmpty) {
      return;
    }
    final laidOut = CanvasViewportMath.layoutPages(
      pages,
      viewMode: state.viewMode,
      activePageIndex: safeIndex,
    );
    final targetRect = state.viewMode == CanvasViewMode.singlePage
        ? laidOut.first.worldRect
        : laidOut[safeIndex].worldRect;
    final pan = CanvasViewportMath.centerPageRect(
      pageRect: targetRect,
      viewportSize: state.viewportSize,
      zoom: state.zoom,
    );
    state = state.copyWith(panOffset: pan);
  }

  /// Switches between continuous vertical scrolling and single-page view.
  void setViewMode(
    CanvasViewMode mode,
    List<NotebookPage> pages,
    int activePageIndex,
  ) {
    if (state.viewMode == mode) {
      return;
    }
    state = state.copyWith(viewMode: mode);
    goToPage(pages, activePageIndex);
  }

  void _syncActivePageFromCamera(List<NotebookPage> pages) {
    if (state.viewMode != CanvasViewMode.continuousVertical || pages.isEmpty) {
      return;
    }
    final laidOut = CanvasViewportMath.layoutPages(
      pages,
      viewMode: state.viewMode,
    );
    final visibleIndex = CanvasViewportMath.findMostVisiblePageIndex(
      laidOutPages: laidOut,
      panOffset: state.panOffset,
      zoom: state.zoom,
      viewportSize: state.viewportSize,
    );
    _workspace.setCurrentPageIndex(visibleIndex);
  }
}

/// Riverpod provider for [ViewportController].
final viewportControllerProvider =
    NotifierProvider<ViewportController, ViewportState>(
  ViewportController.new,
);
