import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';

/// Persistence contract for folder-based `.inkdesk` project packages.
///
/// A `.inkdesk` directory contains:
/// - `manifest.json` (schema version, document metadata, page index)
/// - `pages/<pageId>.json` (vector annotations per page)
/// - `assets/` (copied local image assets)
/// - `source.pdf` or relative/absolute reference metadata
/// - `thumbnails/` (cached page thumbnails)
/// - `.recovery/` (autosave recovery snapshots)
abstract interface class ProjectStore {
  /// Writes [document] to [projectDirectoryPath] using atomic manifest/page writes.
  Future<Result<void>> writeProject(
    InkDocument document,
    String projectDirectoryPath,
  );

  /// Loads and migrates a `.inkdesk` project from [projectDirectoryPath].
  Future<Result<InkDocument>> readProject(String projectDirectoryPath);
}
