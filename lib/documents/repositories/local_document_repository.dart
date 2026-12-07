import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/documents/repositories/document_repository.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:inkdesk/storage/local_metadata_store.dart';
import 'package:inkdesk/storage/project_store.dart';
import 'package:path/path.dart' as p;

/// Local-first [DocumentRepository] backed by [ProjectStore], [PdfRenderService],
/// and a local SQLite/JSON recents index in app-support storage.
final class LocalDocumentRepository implements DocumentRepository {
  /// Creates a [LocalDocumentRepository].
  LocalDocumentRepository({
    required this.projectStore,
    required this.fileSystem,
    required this.idGenerator,
    this.pdfRenderService,
    LocalMetadataStore? metadataStore,
  }) : _metadataStore = metadataStore ??
            SqliteMetadataStore(
              fileSystem: fileSystem,
              enableNativeSqlite: false,
            );

  /// Project folder persistence store.
  final ProjectStore projectStore;

  /// Platform filesystem abstraction.
  final FileSystemService fileSystem;

  /// Unique ID generator.
  final IdGenerator idGenerator;

  /// Optional PDF render service for opening immutable source PDFs.
  final PdfRenderService? pdfRenderService;

  final LocalMetadataStore _metadataStore;

  ProjectStore get _projectStore => projectStore;
  FileSystemService get _fs => fileSystem;
  IdGenerator get _ids => idGenerator;

  @override
  Future<Result<InkDocument>> createCustomNotebook({
    required String title,
    PageTemplateKind template = PageTemplateKind.blank,
    PageBackgroundPreset background = PageBackgroundPreset.white,
    double pageWidth = AppConstants.a4WidthPt,
    double pageHeight = AppConstants.a4HeightPt,
  }) async {
    final now = DateTime.now().toUtc();
    final doc = InkDocument(
      id: _ids.nextId(),
      title: title.trim().isEmpty ? 'Untitled Notebook' : title.trim(),
      kind: DocumentKind.customNotebook,
      pages: <NotebookPage>[
        NotebookPage(
          id: _ids.nextId(),
          index: 0,
          width: pageWidth,
          height: pageHeight,
          backgroundPreset: background,
          backgroundColorValue: background.defaultArgb,
          template: template,
        ),
      ],
      createdAt: now,
      updatedAt: now,
      saveState: SaveState.unsavedChanges,
    );
    return Success<InkDocument>(doc);
  }

  @override
  Future<Result<InkDocument>> openPdfDocument(
    String pdfPath, {
    String? password,
  }) async {
    final service = pdfRenderService;
    if (service == null) {
      return const Failure<InkDocument>(
        UnsupportedFeatureError(
          message: 'PDF rendering engine is not configured.',
          recoverySuggestion: 'Check PDFium service dependency injection.',
        ),
      );
    }

    final opened = await service.openFile(pdfPath, password: password);
    if (opened case Failure<PdfDocumentInfo>(:final error, :final stackTrace)) {
      return Failure<InkDocument>(error, stackTrace: stackTrace);
    }

    final info = (opened as Success<PdfDocumentInfo>).value;
    await service.closeDocument(info.documentId);

    final now = DateTime.now().toUtc();
    final fallbackTitle = p.basenameWithoutExtension(pdfPath);
    final docTitle =
        (info.title != null && info.title!.trim().isNotEmpty)
            ? info.title!.trim()
            : (fallbackTitle.isEmpty ? 'Untitled PDF' : fallbackTitle);

    final pages = <NotebookPage>[
      for (final descriptor in info.pages)
        NotebookPage(
          id: 'pdf-page-${descriptor.pageIndex + 1}',
          index: descriptor.pageIndex,
          width: descriptor.widthPoints,
          height: descriptor.heightPoints,
          rotation: _toPageRotation(descriptor.rotationDegrees),
        ),
    ];

    if (pages.isEmpty) {
      return const Failure<InkDocument>(
        PdfLoadError(
          message: 'This PDF contains zero pages.',
          recoverySuggestion: 'Choose another PDF file.',
          isCorrupt: true,
        ),
      );
    }

    return Success<InkDocument>(
      InkDocument(
        id: idGenerator.nextId(),
        title: docTitle,
        kind: DocumentKind.pdfNotebook,
        sourcePdfPath: pdfPath,
        pages: pages,
        createdAt: now,
        updatedAt: now,
        saveState: SaveState.unsavedChanges,
      ),
    );
  }

  static PageRotation _toPageRotation(int degrees) => switch (degrees) {
        90 => PageRotation.deg90,
        180 => PageRotation.deg180,
        270 => PageRotation.deg270,
        _ => PageRotation.deg0,
      };

  @override
  Future<Result<InkDocument>> openProject(String projectPath) async {
    final loaded = await _projectStore.readProject(projectPath);
    if (loaded case Success<InkDocument>(:final value)) {
      await _recordRecent(value);
      return Success<InkDocument>(value.copyWith(saveState: SaveState.saved));
    }
    return loaded;
  }

  @override
  Future<Result<InkDocument>> saveDocument(InkDocument document) async {
    var targetPath = document.projectPath;
    if (targetPath == null || targetPath.isEmpty) {
      final docsDirResult = await _fs.getDefaultDocumentsDirectory();
      if (docsDirResult
          case Failure<String>(:final error, :final stackTrace)) {
        return Failure<InkDocument>(error, stackTrace: stackTrace);
      }
      final docsDir = (docsDirResult as Success<String>).value;
      final slug = _sanitizeFileName(document.title);
      targetPath = p.join(docsDir, '$slug${AppConstants.projectExtension}');
    }
    return saveDocumentAs(document, targetPath);
  }

  @override
  Future<Result<InkDocument>> saveDocumentAs(
    InkDocument document,
    String destinationPath,
  ) async {
    final normalizedPath = destinationPath.endsWith(AppConstants.projectExtension)
        ? destinationPath
        : '$destinationPath${AppConstants.projectExtension}';
    final updated = document.copyWith(
      projectPath: normalizedPath,
      updatedAt: DateTime.now().toUtc(),
      saveState: SaveState.saved,
    );
    final writeResult = await _projectStore.writeProject(updated, normalizedPath);
    if (writeResult case Failure<void>(:final error, :final stackTrace)) {
      return Failure<InkDocument>(error, stackTrace: stackTrace);
    }
    await _recordRecent(updated);
    return Success<InkDocument>(updated);
  }

  @override
  Future<Result<List<RecentDocumentEntry>>> listRecentDocuments({
    int limit = 25,
  }) =>
      _metadataStore.listRecentDocuments(limit: limit);

  @override
  Future<Result<void>> removeRecentDocument(String documentId) =>
      _metadataStore.removeRecentDocument(documentId);

  Future<void> _recordRecent(InkDocument doc) async {
    final path = doc.projectPath;
    if (path == null) {
      return;
    }
    await _metadataStore.upsertRecentDocument(
      RecentDocumentEntry(
        id: doc.id,
        title: doc.title,
        kind: doc.kind,
        path: path,
        lastOpenedAt: DateTime.now().toUtc(),
        pageCount: doc.pageCount,
      ),
    );
  }

  static String _sanitizeFileName(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    return cleaned.isEmpty ? 'Untitled_Notebook' : cleaned;
  }
}
