import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:material_ui/material_ui.dart';

/// Asynchronously renders an immutable PDF page via [PdfRenderService] at a
/// zoom-bucketed pixel density, cancelling stale requests on scroll/zoom.
class PdfPageBackgroundWidget extends ConsumerStatefulWidget {
  /// Creates a [PdfPageBackgroundWidget].
  const PdfPageBackgroundWidget({
    required this.pdfSessionId,
    required this.page,
    required this.zoom,
    super.key,
  });

  /// Opened PDF session ID in [PdfRenderService].
  final String pdfSessionId;

  /// Page descriptor (dimensions in 72-DPI points).
  final NotebookPage page;

  /// Current viewport zoom factor.
  final double zoom;

  @override
  ConsumerState<PdfPageBackgroundWidget> createState() =>
      _PdfPageBackgroundWidgetState();
}

class _PdfPageBackgroundWidgetState
    extends ConsumerState<PdfPageBackgroundWidget> {
  ui.Image? _decodedImage;
  CancellationToken? _activeToken;
  int _generation = 0;
  double _lastBucketScale = -1;
  bool _hasError = false;

  static double _snapZoomBucket(double zoom, double dpr) {
    final effective = (zoom * dpr).clamp(0.5, 6.0);
    const buckets = <double>[0.75, 1, 1.5, 2, 3, 4, 6];
    for (final b in buckets) {
      if (effective <= b) {
        return b;
      }
    }
    return buckets.last;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_requestRenderIfNeeded());
      }
    });
  }

  @override
  void didUpdateWidget(covariant PdfPageBackgroundWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pdfSessionId != widget.pdfSessionId ||
        oldWidget.page.index != widget.page.index ||
        oldWidget.zoom != widget.zoom) {
      unawaited(_requestRenderIfNeeded());
    }
  }

  @override
  void dispose() {
    _activeToken?.cancel();
    _decodedImage?.dispose();
    super.dispose();
  }

  Future<void> _requestRenderIfNeeded() async {
    if (!mounted) {
      return;
    }
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final bucket = _snapZoomBucket(widget.zoom, dpr);
    if (_decodedImage != null && (_lastBucketScale - bucket).abs() < 0.01) {
      return;
    }

    _activeToken?.cancel();
    final token = CancellationToken();
    _activeToken = token;
    final gen = ++_generation;

    final service = ref.read(pdfRenderServiceProvider);
    final targetW = math.max(1, (widget.page.width * bucket).round());
    final targetH = math.max(1, (widget.page.height * bucket).round());

    final result = await service.renderPage(
      PdfRenderRequest(
        documentId: widget.pdfSessionId,
        pageIndex: widget.page.index,
        targetWidthPx: targetW,
        targetHeightPx: targetH,
        devicePixelRatio: dpr,
        renderGeneration: gen,
      ),
      cancellationToken: token,
    );

    if (!mounted || token.isCancelled || gen != _generation) {
      return;
    }

    if (result case Success<PdfRenderedPage>(:final value)) {
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        value.rgbaBytes,
        value.widthPx,
        value.heightPx,
        value.pixelOrder == PdfPixelOrder.bgra8888
            ? ui.PixelFormat.bgra8888
            : ui.PixelFormat.rgba8888,
        completer.complete,
      );
      final nextImage = await completer.future;
      if (!mounted || token.isCancelled || gen != _generation) {
        nextImage.dispose();
        return;
      }
      final prev = _decodedImage;
      setState(() {
        _decodedImage = nextImage;
        _lastBucketScale = bucket;
        _hasError = false;
      });
      prev?.dispose();
    } else {
      setState(() => _hasError = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_decodedImage != null) {
      return RawImage(
        image: _decodedImage,
        fit: BoxFit.fill,
      );
    }
    return Container(
      color: Colors.white,
      alignment: Alignment.center,
      child: _hasError
          ? const Icon(
              Icons.broken_image_outlined,
              size: 36,
              color: Color(0xFF94A3B8),
            )
          : Text(
              'Rendering page ${widget.page.index + 1}…',
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
            ),
    );
  }
}
