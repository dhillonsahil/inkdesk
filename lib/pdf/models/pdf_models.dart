import 'dart:typed_data';

/// Metadata describing a single page inside an immutable source PDF.
final class PdfPageDescriptor {
  /// Creates a [PdfPageDescriptor].
  const PdfPageDescriptor({
    required this.pageIndex,
    required this.widthPoints,
    required this.heightPoints,
    this.rotationDegrees = 0,
  });

  /// Zero-based PDF page index.
  final int pageIndex;

  /// Unrotated page width in 72-DPI PDF points.
  final double widthPoints;

  /// Unrotated page height in 72-DPI PDF points.
  final double heightPoints;

  /// Intrinsic PDF page rotation in degrees (0, 90, 180, 270).
  final int rotationDegrees;
}

/// Summary metadata returned after opening a PDF document.
final class PdfDocumentInfo {
  /// Creates a [PdfDocumentInfo].
  const PdfDocumentInfo({
    required this.documentId,
    required this.filePath,
    required this.pageCount,
    required this.pages,
    this.title,
    this.isEncrypted = false,
  });

  /// Engine handle/session identifier.
  final String documentId;

  /// Absolute local path to the immutable source PDF.
  final String filePath;

  /// Total page count.
  final int pageCount;

  /// Descriptors for each page.
  final List<PdfPageDescriptor> pages;

  /// Optional embedded PDF title metadata.
  final String? title;

  /// Whether the PDF was encrypted.
  final bool isEncrypted;
}

/// Request parameters for rasterizing a PDF page or tile off the UI thread.
final class PdfRenderRequest {
  /// Creates a [PdfRenderRequest].
  const PdfRenderRequest({
    required this.documentId,
    required this.pageIndex,
    required this.targetWidthPx,
    required this.targetHeightPx,
    required this.devicePixelRatio,
    this.rotationDegrees = 0,
    this.renderGeneration = 0,
  });

  /// Opened PDF session ID.
  final String documentId;

  /// Zero-based page index.
  final int pageIndex;

  /// Desired output bitmap width in physical pixels.
  final int targetWidthPx;

  /// Desired output bitmap height in physical pixels.
  final int targetHeightPx;

  /// Display device pixel ratio.
  final double devicePixelRatio;

  /// Requested rotation in degrees.
  final int rotationDegrees;

  /// Monotonic generation token used to cancel stale zoom/scroll renders.
  final int renderGeneration;
}

/// Pixel channel layout returned by `PdfRenderService.renderPage`.
enum PdfPixelOrder {
  /// Standard RGBA8888 byte order.
  rgba8888,

  /// Native BGRA8888 byte order (zero-copy from PDFium).
  bgra8888,
}

/// Rasterized RGBA/BGRA page output produced by `PdfRenderService`.
final class PdfRenderedPage {
  /// Creates a [PdfRenderedPage].
  const PdfRenderedPage({
    required this.pageIndex,
    required this.widthPx,
    required this.heightPx,
    required this.rgbaBytes,
    required this.renderGeneration,
    this.pixelOrder = PdfPixelOrder.rgba8888,
  });

  /// Zero-based page index.
  final int pageIndex;

  /// Bitmap width in pixels.
  final int widthPx;

  /// Bitmap height in pixels.
  final int heightPx;

  /// Raw 4-bytes-per-pixel buffer in [pixelOrder].
  final Uint8List rgbaBytes;

  /// Generation token matching [PdfRenderRequest.renderGeneration].
  final int renderGeneration;

  /// Pixel byte order of [rgbaBytes].
  final PdfPixelOrder pixelOrder;
}

/// Output format for asynchronous export jobs.
enum ExportFormat {
  /// Flattened PDF with vector annotations merged over source pages.
  flattenedPdf,

  /// Per-page raster PNG images.
  pngImages,
}

/// User-selected export options.
final class ExportOptions {
  /// Creates [ExportOptions].
  const ExportOptions({
    required this.outputPath,
    required this.format,
    required this.pageIndices,
    this.includeAnnotations = true,
    this.flattenAnnotations = true,
    this.dpi = 150,
    this.overwriteConfirmed = false,
  });

  /// Destination file path (for PDF) or directory path (for PNG export).
  final String outputPath;

  /// Target format.
  final ExportFormat format;

  /// Zero-based page indices to export.
  final List<int> pageIndices;

  /// Whether annotations should be rendered onto exported pages.
  final bool includeAnnotations;

  /// Whether annotations are flattened into the PDF content stream.
  final bool flattenAnnotations;

  /// Target raster DPI when rasterizing or exporting PNGs.
  final int dpi;

  /// Explicit confirmation guard preventing accidental overwrite of source PDFs.
  final bool overwriteConfirmed;
}

/// Progress update emitted during asynchronous export.
final class ExportProgress {
  /// Creates an [ExportProgress].
  const ExportProgress({
    required this.completedPages,
    required this.totalPages,
    this.statusMessage = '',
  });

  /// Number of pages completed so far.
  final int completedPages;

  /// Total pages queued for export.
  final int totalPages;

  /// Human-readable step description.
  final String statusMessage;

  /// Fractional progress in `[0.0, 1.0]`.
  double get fraction => totalPages <= 0 ? 0.0 : completedPages / totalPages;
}
