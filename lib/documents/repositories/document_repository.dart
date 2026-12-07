import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';

/// Repository interface for creating, loading, saving, and indexing local
/// InkDesk projects and PDF notebooks.
abstract interface class DocumentRepository {
  /// Creates a new custom notebook initialized with one blank or templated page.
  Future<Result<InkDocument>> createCustomNotebook({
    required String title,
    PageTemplateKind template = PageTemplateKind.blank,
    PageBackgroundPreset background = PageBackgroundPreset.white,
  });

  /// Opens an existing local PDF as a non-destructive [DocumentKind.pdfNotebook].
  Future<Result<InkDocument>> openPdfDocument(
    String pdfPath, {
    String? password,
  });

  /// Opens an existing `.inkdesk` project directory from disk.
  Future<Result<InkDocument>> openProject(String projectPath);

  /// Saves [document] atomically to its configured [InkDocument.projectPath].
  Future<Result<InkDocument>> saveDocument(InkDocument document);

  /// Saves [document] to a new [destinationPath] without modifying the original.
  Future<Result<InkDocument>> saveDocumentAs(
    InkDocument document,
    String destinationPath,
  );

  /// Returns recently opened documents ordered by most recent first.
  Future<Result<List<RecentDocumentEntry>>> listRecentDocuments({
    int limit = 25,
  });

  /// Removes a single entry from the recent documents index.
  Future<Result<void>> removeRecentDocument(String documentId);
}
