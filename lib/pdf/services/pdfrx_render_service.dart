import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/pdf/services/lru_pdf_page_cache.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:pdfrx/pdfrx.dart' as pdfrx;

/// PDFium-backed [PdfRenderService] powered by `pdfrx`.
///
/// Renders pages off the UI isolate via PDFium's worker pool, maintains an
/// [LruPdfPageCache], supports cancellation of obsolete zoom/scroll renders,
/// and never modifies the source PDF file.
final class PdfrxRenderService
    implements PdfRenderService, PdfDocumentInspector {
  /// Creates a [PdfrxRenderService].
  PdfrxRenderService({
    required this.idGenerator,
    LruPdfPageCache? cache,
  }) : _cache = cache ?? LruPdfPageCache();

  /// Generates session document IDs.
  final IdGenerator idGenerator;

  final LruPdfPageCache _cache;
  final Map<String, pdfrx.PdfDocument> _openDocuments =
      <String, pdfrx.PdfDocument>{};
  bool _initialized = false;

  /// Maximum bitmap dimension on either axis to guard memory on huge PDFs/800% zoom.
  static const int maxRenderEdgePx = 4096;

  /// Exposed cache instance for diagnostics and memory monitoring.
  LruPdfPageCache get cache => _cache;

  Future<void> _ensureInitialized() async {
    if (_initialized) {
      return;
    }
    await pdfrx.pdfrxFlutterInitialize();
    _initialized = true;
  }

  @override
  Future<Result<PdfDocumentInfo>> openFile(
    String filePath, {
    String? password,
  }) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return Failure<PdfDocumentInfo>(
          FileSystemError(
            message: 'PDF file not found.',
            recoverySuggestion:
                'Verify the file was not moved or deleted: $filePath',
            path: filePath,
          ),
        );
      }

      await _ensureInitialized();

      var attemptedPassword = false;
      final doc = await pdfrx.PdfDocument.openFile(
        filePath,
        firstAttemptByEmptyPassword: password == null,
        passwordProvider: password == null
            ? null
            : () {
                if (attemptedPassword) {
                  return null;
                }
                attemptedPassword = true;
                return password;
              },
      );

      final documentId = idGenerator.nextId();
      _openDocuments[documentId] = doc;

      final pages = <PdfPageDescriptor>[
        for (var i = 0; i < doc.pages.length; i++)
          PdfPageDescriptor(
            pageIndex: i,
            widthPoints: doc.pages[i].width,
            heightPoints: doc.pages[i].height,
            rotationDegrees: _rotationToDegrees(doc.pages[i].rotation),
          ),
      ];

      return Success<PdfDocumentInfo>(
        PdfDocumentInfo(
          documentId: documentId,
          filePath: filePath,
          pageCount: doc.pages.length,
          pages: pages,
          isEncrypted: doc.isEncrypted,
        ),
      );
    } on pdfrx.PdfPasswordException catch (e, st) {
      return Failure<PdfDocumentInfo>(
        PdfLoadError(
          message: password == null
              ? 'This PDF is password-protected.'
              : 'Incorrect PDF password.',
          recoverySuggestion: 'Enter the document password to open it.',
          isPasswordProtected: true,
          technicalDetails: e.message,
          cause: e,
        ),
        stackTrace: st,
      );
    } on pdfrx.PdfException catch (e, st) {
      return Failure<PdfDocumentInfo>(
        PdfLoadError(
          message: 'Unable to open PDF document.',
          recoverySuggestion:
              'The PDF may be corrupt, malformed, or use an unsupported feature.',
          isCorrupt: true,
          technicalDetails: e.message,
          cause: e,
        ),
        stackTrace: st,
      );
    } on Exception catch (e, st) {
      return Failure<PdfDocumentInfo>(
        PdfLoadError(
          message: 'Failed to initialize PDFium or read PDF.',
          recoverySuggestion:
              'Ensure the file is a valid PDF and desktop PDFium binaries are installed.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<Result<PdfRenderedPage>> renderPage(
    PdfRenderRequest request, {
    CancellationToken? cancellationToken,
  }) async {
    if (cancellationToken?.isCancelled ?? false) {
      return const Failure<PdfRenderedPage>(
        ExportError(
          message: 'Page render cancelled.',
          recoverySuggestion: 'Scroll or zoom settled; request skipped.',
          wasCancelled: true,
        ),
      );
    }

    final doc = _openDocuments[request.documentId];
    if (doc == null) {
      return const Failure<PdfRenderedPage>(
        PdfLoadError(
          message: 'PDF document session is not open.',
          recoverySuggestion: 'Reopen the PDF document.',
        ),
      );
    }
    if (request.pageIndex < 0 || request.pageIndex >= doc.pages.length) {
      return Failure<PdfRenderedPage>(
        PdfLoadError(
          message: 'Requested PDF page ${request.pageIndex + 1} is out of range.',
          recoverySuggestion: 'Select a valid page number.',
        ),
      );
    }

    // Clamp bitmap dimensions safely so 800% zoom on huge blueprints won't OOM.
    final clampedSize = _clampDimensions(
      request.targetWidthPx,
      request.targetHeightPx,
    );

    final cacheKey = PdfPageCacheKey(
      documentId: request.documentId,
      pageIndex: request.pageIndex,
      widthPx: clampedSize.width,
      heightPx: clampedSize.height,
      rotationDegrees: request.rotationDegrees,
    );

    final cached = _cache.get(cacheKey);
    if (cached != null) {
      return Success<PdfRenderedPage>(
        PdfRenderedPage(
          pageIndex: cached.pageIndex,
          widthPx: cached.widthPx,
          heightPx: cached.heightPx,
          rgbaBytes: cached.rgbaBytes,
          renderGeneration: request.renderGeneration,
          pixelOrder: cached.pixelOrder,
        ),
      );
    }

    final pdfPage = doc.pages[request.pageIndex];
    final pdfrxToken = pdfPage.createCancellationToken();
    pdfrx.PdfImage? renderedImage;

    try {
      if (cancellationToken?.isCancelled ?? false) {
        pdfrxToken.cancel();
        return const Failure<PdfRenderedPage>(
          ExportError(
            message: 'Page render cancelled.',
            recoverySuggestion: 'Scroll or zoom settled; request skipped.',
            wasCancelled: true,
          ),
        );
      }

      renderedImage = await pdfPage.render(
        width: clampedSize.width,
        height: clampedSize.height,
        fullWidth: clampedSize.width.toDouble(),
        fullHeight: clampedSize.height.toDouble(),
        backgroundColor: 0xFFFFFFFF,
        cancellationToken: pdfrxToken,
      );

      if (cancellationToken?.isCancelled ?? false) {
        return const Failure<PdfRenderedPage>(
          ExportError(
            message: 'Page render cancelled.',
            recoverySuggestion: 'Scroll or zoom settled; request skipped.',
            wasCancelled: true,
          ),
        );
      }

      if (renderedImage == null) {
        return const Failure<PdfRenderedPage>(
          PdfLoadError(
            message: 'PDF page render returned empty output.',
            recoverySuggestion: 'Zoom or scroll to retry rendering.',
          ),
        );
      }

      final bytesCopy = Uint8List.fromList(renderedImage.pixels);
      final output = PdfRenderedPage(
        pageIndex: request.pageIndex,
        widthPx: renderedImage.width,
        heightPx: renderedImage.height,
        rgbaBytes: bytesCopy,
        renderGeneration: request.renderGeneration,
        pixelOrder: PdfPixelOrder.bgra8888,
      );

      _cache.put(cacheKey, output);
      return Success<PdfRenderedPage>(output);
    } on pdfrx.PdfException catch (e, st) {
      return Failure<PdfRenderedPage>(
        PdfLoadError(
          message: 'PDF page failed to render.',
          recoverySuggestion: 'The page may contain malformed vector streams.',
          isCorrupt: true,
          technicalDetails: e.message,
          cause: e,
        ),
        stackTrace: st,
      );
    } on Exception catch (e, st) {
      return Failure<PdfRenderedPage>(
        PdfLoadError(
          message: 'Unexpected error rendering PDF page.',
          recoverySuggestion: 'Retry or clear PDF render cache in Settings.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    } finally {
      renderedImage?.dispose();
    }
  }

  @override
  Future<Result<List<PdfOutlineEntry>>> loadOutline(String documentId) async {
    final doc = _openDocuments[documentId];
    if (doc == null) {
      return const Success<List<PdfOutlineEntry>>(<PdfOutlineEntry>[]);
    }
    try {
      final nodes = await doc.loadOutline();
      final flat = <PdfOutlineEntry>[];
      void visit(List<pdfrx.PdfOutlineNode> children, int depth) {
        for (final node in children) {
          final destPage = node.dest?.pageNumber;
          flat.add(
            PdfOutlineEntry(
              title: node.title,
              pageIndex: destPage == null
                  ? -1
                  : (destPage - 1).clamp(0, doc.pages.length - 1),
              level: depth,
            ),
          );
          if (node.children.isNotEmpty) {
            visit(node.children, depth + 1);
          }
        }
      }

      visit(nodes, 0);
      return Success<List<PdfOutlineEntry>>(flat);
    } on Exception catch (e, st) {
      return Failure<List<PdfOutlineEntry>>(
        PdfLoadError(
          message: 'Failed to load PDF outline.',
          recoverySuggestion: 'The PDF may not include a valid outline tree.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<Result<String>> extractPageText(
    String documentId,
    int pageIndex,
  ) async {
    final doc = _openDocuments[documentId];
    if (doc == null || pageIndex < 0 || pageIndex >= doc.pages.length) {
      return const Success<String>('');
    }
    try {
      final raw = await doc.pages[pageIndex].loadText();
      return Success<String>(raw?.fullText ?? '');
    } on Exception catch (e, st) {
      return Failure<String>(
        PdfLoadError(
          message: 'Could not extract text from PDF page ${pageIndex + 1}.',
          recoverySuggestion:
              'The page may be a scanned image without an embedded text layer.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<void> clearCache({String? documentId}) async {
    if (documentId == null) {
      _cache.clearAll();
    } else {
      _cache.clearDocument(documentId);
    }
  }

  @override
  Future<void> closeDocument(String documentId) async {
    _cache.clearDocument(documentId);
    final doc = _openDocuments.remove(documentId);
    if (doc != null) {
      await doc.dispose();
    }
  }

  @override
  Future<void> dispose() async {
    _cache.clearAll();
    final docs = _openDocuments.values.toList();
    _openDocuments.clear();
    for (final doc in docs) {
      await doc.dispose();
    }
  }

  static int _rotationToDegrees(pdfrx.PdfPageRotation rotation) =>
      switch (rotation) {
        pdfrx.PdfPageRotation.none => 0,
        pdfrx.PdfPageRotation.clockwise90 => 90,
        pdfrx.PdfPageRotation.clockwise180 => 180,
        pdfrx.PdfPageRotation.clockwise270 => 270,
      };

  static ({int width, int height}) _clampDimensions(int w, int h) {
    final safeW = math.max(1, w);
    final safeH = math.max(1, h);
    final maxDim = math.max(safeW, safeH);
    if (maxDim <= maxRenderEdgePx) {
      return (width: safeW, height: safeH);
    }
    final scale = maxRenderEdgePx / maxDim;
    return (
      width: math.max(1, (safeW * scale).round()),
      height: math.max(1, (safeH * scale).round()),
    );
  }
}
