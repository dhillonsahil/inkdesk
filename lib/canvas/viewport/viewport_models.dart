import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/documents/models/document_models.dart';

/// Page layout mode inside the central workspace canvas.
enum CanvasViewMode {
  /// Pages arranged vertically with spacing for continuous scrolling.
  continuousVertical,

  /// Displays one active page at a time centered in the canvas.
  singlePage,
}

/// A [NotebookPage] positioned inside document world space (72-DPI points).
@immutable
final class LaidOutPage {
  /// Creates a [LaidOutPage].
  const LaidOutPage({
    required this.page,
    required this.worldRect,
  });

  /// Underlying page model.
  final NotebookPage page;

  /// Bounding rectangle in world coordinates (already accounting for rotation).
  final Rect worldRect;
}

/// Pure geometry helpers for canvas layout, cursor-centered zoom, and
/// coordinate conversions between viewport pixels and page-local points.
abstract final class CanvasViewportMath {
  /// Vertical gap between pages in continuous scroll mode (world points).
  static const double pageSpacing = 28;

  /// Outer padding around pages inside the canvas (world points).
  static const double canvasPadding = 36;

  /// Effective `(width, height)` of [page] after applying [NotebookPage.rotation].
  static Size effectivePageSize(NotebookPage page) {
    final isQuarterTurn =
        page.rotation == PageRotation.deg90 ||
        page.rotation == PageRotation.deg270;
    return isQuarterTurn
        ? Size(page.height, page.width)
        : Size(page.width, page.height);
  }

  /// Computes world-space rectangles for [pages] under [viewMode].
  static List<LaidOutPage> layoutPages(
    List<NotebookPage> pages, {
    required CanvasViewMode viewMode,
    int activePageIndex = 0,
  }) {
    if (pages.isEmpty) {
      return const <LaidOutPage>[];
    }

    if (viewMode == CanvasViewMode.singlePage) {
      final safeIndex = activePageIndex.clamp(0, pages.length - 1);
      final page = pages[safeIndex];
      final size = effectivePageSize(page);
      return <LaidOutPage>[
        LaidOutPage(
          page: page,
          worldRect: Rect.fromLTWH(0, 0, size.width, size.height),
        ),
      ];
    }

    var maxWidth = 0.0;
    for (final page in pages) {
      final w = effectivePageSize(page).width;
      if (w > maxWidth) {
        maxWidth = w;
      }
    }

    final result = <LaidOutPage>[];
    var currentY = 0.0;
    for (final page in pages) {
      final size = effectivePageSize(page);
      final left = (maxWidth - size.width) / 2;
      result.add(
        LaidOutPage(
          page: page,
          worldRect: Rect.fromLTWH(left, currentY, size.width, size.height),
        ),
      );
      currentY += size.height + pageSpacing;
    }
    return result;
  }

  /// Computes total world bounds covering all [laidOutPages].
  static Rect computeWorldBounds(List<LaidOutPage> laidOutPages) {
    if (laidOutPages.isEmpty) {
      return Rect.zero;
    }
    var bounds = laidOutPages.first.worldRect;
    for (var i = 1; i < laidOutPages.length; i++) {
      bounds = bounds.expandToInclude(laidOutPages[i].worldRect);
    }
    return bounds;
  }

  /// Converts a screen-local [viewportPoint] to document world coordinates.
  static Offset viewportToWorld({
    required Offset viewportPoint,
    required Offset panOffset,
    required double zoom,
  }) {
    return Offset(
      (viewportPoint.dx - panOffset.dx) / zoom,
      (viewportPoint.dy - panOffset.dy) / zoom,
    );
  }

  /// Converts a document [worldPoint] to screen-local viewport coordinates.
  static Offset worldToViewport({
    required Offset worldPoint,
    required Offset panOffset,
    required double zoom,
  }) {
    return Offset(
      worldPoint.dx * zoom + panOffset.dx,
      worldPoint.dy * zoom + panOffset.dy,
    );
  }

  /// Computes the new `(zoom, panOffset)` pair that keeps [focalViewportPoint]
  /// anchored to the exact same world point before and after zooming.
  static ({double zoom, Offset panOffset}) zoomAroundFocalPoint({
    required double currentZoom,
    required double targetZoom,
    required Offset currentPanOffset,
    required Offset focalViewportPoint,
  }) {
    final clampedZoom = targetZoom.clamp(
      AppConstants.minZoom,
      AppConstants.maxZoom,
    );
    final worldUnderCursor = viewportToWorld(
      viewportPoint: focalViewportPoint,
      panOffset: currentPanOffset,
      zoom: currentZoom,
    );
    final nextPanOffset = Offset(
      focalViewportPoint.dx - worldUnderCursor.dx * clampedZoom,
      focalViewportPoint.dy - worldUnderCursor.dy * clampedZoom,
    );
    return (zoom: clampedZoom, panOffset: nextPanOffset);
  }

  /// Computes a zoom level fitting [page] width inside [viewportSize].
  static double fitWidthZoom({
    required NotebookPage page,
    required Size viewportSize,
    double paddingPx = canvasPadding,
  }) {
    final pageSize = effectivePageSize(page);
    final availableWidth = math.max(64, viewportSize.width - paddingPx * 2);
    final zoom = availableWidth / pageSize.width;
    return zoom.clamp(AppConstants.minZoom, AppConstants.maxZoom);
  }

  /// Computes a zoom level fitting the entire [page] inside [viewportSize].
  static double fitPageZoom({
    required NotebookPage page,
    required Size viewportSize,
    double paddingPx = canvasPadding,
  }) {
    final pageSize = effectivePageSize(page);
    final availableWidth = math.max(64, viewportSize.width - paddingPx * 2);
    final availableHeight = math.max(64, viewportSize.height - paddingPx * 2);
    final zoom = math.min(
      availableWidth / pageSize.width,
      availableHeight / pageSize.height,
    );
    return zoom.clamp(AppConstants.minZoom, AppConstants.maxZoom);
  }

  /// Returns a `panOffset` that centers [pageRect] inside [viewportSize] at [zoom].
  static Offset centerPageRect({
    required Rect pageRect,
    required Size viewportSize,
    required double zoom,
  }) {
    final scaledWidth = pageRect.width * zoom;
    final scaledHeight = pageRect.height * zoom;
    final dx = (viewportSize.width - scaledWidth) / 2 - pageRect.left * zoom;
    final dy = scaledHeight < viewportSize.height
        ? (viewportSize.height - scaledHeight) / 2 - pageRect.top * zoom
        : canvasPadding - pageRect.top * zoom;
    return Offset(dx, dy);
  }

  /// Converts a [viewportPoint] into unrotated page-local coordinates (72-DPI
  /// points relative to `(0, 0)` of `laidOutPage.page`).
  static Offset viewportToPage({
    required Offset viewportPoint,
    required Offset panOffset,
    required double zoom,
    required LaidOutPage laidOutPage,
  }) {
    final world = viewportToWorld(
      viewportPoint: viewportPoint,
      panOffset: panOffset,
      zoom: zoom,
    );
    final localInRotated = world - laidOutPage.worldRect.topLeft;
    final page = laidOutPage.page;
    return switch (page.rotation) {
      PageRotation.deg0 => localInRotated,
      PageRotation.deg90 => Offset(
          localInRotated.dy,
          page.height - localInRotated.dx,
        ),
      PageRotation.deg180 => Offset(
          page.width - localInRotated.dx,
          page.height - localInRotated.dy,
        ),
      PageRotation.deg270 => Offset(
          page.width - localInRotated.dy,
          localInRotated.dx,
        ),
    };
  }

  /// Converts an unrotated `pagePoint` back to viewport screen coordinates.
  static Offset pageToViewport({
    required Offset pagePoint,
    required Offset panOffset,
    required double zoom,
    required LaidOutPage laidOutPage,
  }) {
    final page = laidOutPage.page;
    final rotatedLocal = switch (page.rotation) {
      PageRotation.deg0 => pagePoint,
      PageRotation.deg90 => Offset(
          page.height - pagePoint.dy,
          pagePoint.dx,
        ),
      PageRotation.deg180 => Offset(
          page.width - pagePoint.dx,
          page.height - pagePoint.dy,
        ),
      PageRotation.deg270 => Offset(
          pagePoint.dy,
          page.width - pagePoint.dx,
        ),
    };
    final world = laidOutPage.worldRect.topLeft + rotatedLocal;
    return worldToViewport(
      worldPoint: world,
      panOffset: panOffset,
      zoom: zoom,
    );
  }

  /// Finds the index of the page with the greatest vertical overlap inside the
  /// current viewport, returning `0` when [laidOutPages] is empty.
  static int findMostVisiblePageIndex({
    required List<LaidOutPage> laidOutPages,
    required Offset panOffset,
    required double zoom,
    required Size viewportSize,
  }) {
    if (laidOutPages.isEmpty) {
      return 0;
    }
    var bestIndex = 0;
    var bestOverlap = -1.0;

    for (var i = 0; i < laidOutPages.length; i++) {
      final rect = laidOutPages[i].worldRect;
      final topPx = rect.top * zoom + panOffset.dy;
      final bottomPx = rect.bottom * zoom + panOffset.dy;
      final visibleTop = math.max<double>(0, topPx);
      final visibleBottom = math.min(viewportSize.height, bottomPx);
      final overlap = math.max<double>(0, visibleBottom - visibleTop);
      if (overlap > bestOverlap) {
        bestOverlap = overlap;
        bestIndex = i;
      }
    }
    return bestIndex;
  }
}
