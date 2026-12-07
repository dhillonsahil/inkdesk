import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/canvas/viewport/viewport_models.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/documents/models/document_models.dart';

void main() {
  group('CanvasViewportMath', () {
    const portraitPage = NotebookPage(
      id: 'p1',
      index: 0,
      width: 600,
      height: 800,
    );
    const rotatedPage = NotebookPage(
      id: 'p2',
      index: 1,
      width: 600,
      height: 800,
      rotation: PageRotation.deg90,
    );

    test('effectivePageSize swaps dimensions on 90 and 270 degree rotations', () {
      expect(CanvasViewportMath.effectivePageSize(portraitPage), const Size(600, 800));
      expect(CanvasViewportMath.effectivePageSize(rotatedPage), const Size(800, 600));
    });

    test('zoomAroundFocalPoint keeps world point under cursor invariant', () {
      const focal = Offset(420, 310);
      const initialPan = Offset(60, 40);
      const initialZoom = 1.2;

      final worldBefore = CanvasViewportMath.viewportToWorld(
        viewportPoint: focal,
        panOffset: initialPan,
        zoom: initialZoom,
      );

      final result = CanvasViewportMath.zoomAroundFocalPoint(
        currentZoom: initialZoom,
        targetZoom: 2.4,
        currentPanOffset: initialPan,
        focalViewportPoint: focal,
      );

      final worldAfter = CanvasViewportMath.viewportToWorld(
        viewportPoint: focal,
        panOffset: result.panOffset,
        zoom: result.zoom,
      );

      expect(result.zoom, closeTo(2.4, 1e-6));
      expect(worldAfter.dx, closeTo(worldBefore.dx, 1e-6));
      expect(worldAfter.dy, closeTo(worldBefore.dy, 1e-6));
    });

    test('clamps zoom to AppConstants.minZoom..AppConstants.maxZoom', () {
      final minResult = CanvasViewportMath.zoomAroundFocalPoint(
        currentZoom: 1,
        targetZoom: 0.01,
        currentPanOffset: Offset.zero,
        focalViewportPoint: Offset.zero,
      );
      final maxResult = CanvasViewportMath.zoomAroundFocalPoint(
        currentZoom: 1,
        targetZoom: 25,
        currentPanOffset: Offset.zero,
        focalViewportPoint: Offset.zero,
      );

      expect(minResult.zoom, AppConstants.minZoom);
      expect(maxResult.zoom, AppConstants.maxZoom);
    });

    test('fitWidthZoom and fitPageZoom compute expected scales', () {
      const viewport = Size(672, 472);
      final widthZoom = CanvasViewportMath.fitWidthZoom(
        page: portraitPage,
        viewportSize: viewport,
      );
      final pageZoom = CanvasViewportMath.fitPageZoom(
        page: portraitPage,
        viewportSize: viewport,
      );

      expect(widthZoom, closeTo(1.0, 1e-6));
      expect(pageZoom, closeTo(0.5, 1e-6));
    });

    test('viewportToPage and pageToViewport round-trip across rotations', () {
      for (final rotation in PageRotation.values) {
        final page = portraitPage.copyWith(rotation: rotation);
        final laidOut = CanvasViewportMath.layoutPages(
          <NotebookPage>[page],
          viewMode: CanvasViewMode.singlePage,
        ).first;

        const pagePt = Offset(145, 320);
        const pan = Offset(110, 75);
        const zoom = 1.5;

        final screenPt = CanvasViewportMath.pageToViewport(
          pagePoint: pagePt,
          panOffset: pan,
          zoom: zoom,
          laidOutPage: laidOut,
        );
        final roundTrip = CanvasViewportMath.viewportToPage(
          viewportPoint: screenPt,
          panOffset: pan,
          zoom: zoom,
          laidOutPage: laidOut,
        );

        expect(roundTrip.dx, closeTo(pagePt.dx, 1e-5));
        expect(roundTrip.dy, closeTo(pagePt.dy, 1e-5));
      }
    });

    test('layoutPages separates continuousVertical vs singlePage modes', () {
      final pages = <NotebookPage>[portraitPage, rotatedPage];
      final continuous = CanvasViewportMath.layoutPages(
        pages,
        viewMode: CanvasViewMode.continuousVertical,
      );
      final single = CanvasViewportMath.layoutPages(
        pages,
        viewMode: CanvasViewMode.singlePage,
        activePageIndex: 1,
      );

      expect(continuous.length, 2);
      expect(
        continuous[1].worldRect.top,
        continuous[0].worldRect.bottom + CanvasViewportMath.pageSpacing,
      );
      expect(single.length, 1);
      expect(single.first.page.id, 'p2');
    });
  });
}
