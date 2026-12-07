import 'package:flutter/foundation.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';

/// Immutable flattened entry from a PDF document's Table of Contents / Outline.
@immutable
final class PdfOutlineEntry {
  /// Creates a [PdfOutlineEntry].
  const PdfOutlineEntry({
    required this.title,
    required this.pageIndex,
    required this.level,
  });

  /// Outline heading text.
  final String title;

  /// Target zero-based page index (`-1` if node has no destination).
  final int pageIndex;

  /// Zero-based nesting depth in the outline tree.
  final int level;
}

/// Optional capability interface for [PdfRenderService] implementations that
/// support reading embedded PDF outlines and selectable page text.
abstract interface class PdfDocumentInspector {
  /// Returns flattened Table of Contents / Outline nodes for [documentId].
  Future<Result<List<PdfOutlineEntry>>> loadOutline(String documentId);

  /// Extracts plain selectable text from zero-based [pageIndex] of [documentId].
  Future<Result<String>> extractPageText(String documentId, int pageIndex);
}

/// Cancellation token passed to asynchronous render and export operations.
final class CancellationToken {
  bool _isCancelled = false;

  /// Whether cancellation has been requested.
  bool get isCancelled => _isCancelled;

  /// Signals the operation to abort cleanly at its next checkpoint.
  void cancel() {
    _isCancelled = true;
  }
}

/// Service interface abstracting PDFium (`pdfrx`) page opening, rendering,
/// caching, and disposal off the UI thread.
abstract interface class PdfRenderService {
  /// Opens a local PDF file read-only without modifying the source file.
  Future<Result<PdfDocumentInfo>> openFile(
    String filePath, {
    String? password,
  });

  /// Renders a page bitmap asynchronously with cancellation support.
  Future<Result<PdfRenderedPage>> renderPage(
    PdfRenderRequest request, {
    CancellationToken? cancellationToken,
  });

  /// Invalidates cached bitmaps for [documentId] (or all documents if null).
  Future<void> clearCache({String? documentId});

  /// Releases native PDFium handles associated with [documentId].
  Future<void> closeDocument(String documentId);

  /// Disposes the render service and frees native memory.
  Future<void> dispose();
}

/// Service interface for exporting Custom Notebooks and annotated PDFs
/// asynchronously with progress reporting and cancellation.
// ignore: one_member_abstracts
abstract interface class ExportService {
  /// Exports [document] according to [options], emitting progress updates.
  Future<Result<String>> exportDocument({
    required InkDocument document,
    required ExportOptions options,
    void Function(ExportProgress progress)? onProgress,
    CancellationToken? cancellationToken,
  });
}
