import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';

/// Origin category for an in-document search hit.
enum SearchMatchSource {
  /// Embedded PDF text layer.
  pdfText('PDF Text'),

  /// User [TextAnnotation] box on the canvas.
  annotationText('Text Note'),

  /// Per-page plain notes metadata.
  pageNotes('Page Notes');

  const SearchMatchSource(this.label);

  /// Human-readable source badge label.
  final String label;
}

/// A single local in-document search result pointing to a page and snippet.
@immutable
final class DocumentSearchResult {
  /// Creates a [DocumentSearchResult].
  const DocumentSearchResult({
    required this.pageIndex,
    required this.snippet,
    required this.source,
  });

  /// Zero-based page index where the match occurred.
  final int pageIndex;

  /// Contextual preview around the matched substring.
  final String snippet;

  /// Whether match came from PDF text, annotation text, or page notes.
  final SearchMatchSource source;
}

/// Offline in-document search service scanning local [TextAnnotation]s,
/// [NotebookPage.notes], and embedded PDF page text (when supported by
/// [PdfDocumentInspector]).
final class DocumentSearchService {
  /// Creates a [DocumentSearchService].
  const DocumentSearchService({required this.pdfRenderService});

  /// Active PDF render service (also checked for [PdfDocumentInspector]).
  final PdfRenderService pdfRenderService;

  /// Searches [document] (and optional open PDF session [pdfSessionId]) for
  /// case-insensitive occurrences of [query].
  Future<List<DocumentSearchResult>> search({
    required InkDocument document,
    required String query,
    String? pdfSessionId,
  }) async {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return const <DocumentSearchResult>[];
    }

    final inspector = pdfRenderService is PdfDocumentInspector
        ? pdfRenderService as PdfDocumentInspector
        : null;
    final results = <DocumentSearchResult>[];

    for (final page in document.pages) {
      for (final annotation in page.annotations) {
        if (annotation is TextAnnotation) {
          final lower = annotation.text.toLowerCase();
          final idx = lower.indexOf(normalized);
          if (idx != -1) {
            results.add(
              DocumentSearchResult(
                pageIndex: page.index,
                snippet: _buildSnippet(annotation.text, idx, normalized.length),
                source: SearchMatchSource.annotationText,
              ),
            );
          }
        }
      }

      final notes = page.notes;
      if (notes != null && notes.isNotEmpty) {
        final idx = notes.toLowerCase().indexOf(normalized);
        if (idx != -1) {
          results.add(
            DocumentSearchResult(
              pageIndex: page.index,
              snippet: _buildSnippet(notes, idx, normalized.length),
              source: SearchMatchSource.pageNotes,
            ),
          );
        }
      }

      if (document.kind == DocumentKind.pdfNotebook &&
          pdfSessionId != null &&
          inspector != null) {
        final textResult =
            await inspector.extractPageText(pdfSessionId, page.index);
        if (textResult case Success<String>(value: final fullText)
            when fullText.isNotEmpty) {
          final idx = fullText.toLowerCase().indexOf(normalized);
          if (idx != -1) {
            results.add(
              DocumentSearchResult(
                pageIndex: page.index,
                snippet: _buildSnippet(fullText, idx, normalized.length),
                source: SearchMatchSource.pdfText,
              ),
            );
          }
        }
      }
    }

    return results;
  }

  /// Extracts readable text for a single PDF page [pageIndex].
  Future<Result<String>> extractPageText({
    required String? pdfSessionId,
    required int pageIndex,
  }) async {
    final inspector = pdfRenderService is PdfDocumentInspector
        ? pdfRenderService as PdfDocumentInspector
        : null;
    if (pdfSessionId == null || inspector == null) {
      return const Success<String>('');
    }
    return inspector.extractPageText(pdfSessionId, pageIndex);
  }

  /// Loads flattened outline headings for [pdfSessionId].
  Future<Result<List<PdfOutlineEntry>>> loadOutline(String? pdfSessionId) async {
    final inspector = pdfRenderService is PdfDocumentInspector
        ? pdfRenderService as PdfDocumentInspector
        : null;
    if (pdfSessionId == null || inspector == null) {
      return const Success<List<PdfOutlineEntry>>(<PdfOutlineEntry>[]);
    }
    return inspector.loadOutline(pdfSessionId);
  }

  static String _buildSnippet(String source, int matchIndex, int matchLength) {
    final collapsed = source.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.length <= 72) {
      return collapsed;
    }
    final start = (matchIndex - 20).clamp(0, collapsed.length);
    final end = (matchIndex + matchLength + 36).clamp(start, collapsed.length);
    final prefix = start > 0 ? '…' : '';
    final suffix = end < collapsed.length ? '…' : '';
    return '$prefix${collapsed.substring(start, end)}$suffix';
  }
}

/// Provider for [DocumentSearchService].
final documentSearchServiceProvider = Provider<DocumentSearchService>((ref) {
  return DocumentSearchService(
    pdfRenderService: ref.watch(pdfRenderServiceProvider),
  );
});
