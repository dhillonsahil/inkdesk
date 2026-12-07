import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/documents/services/document_search_service.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:inkdesk/storage/annotation_codec.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:inkdesk/templates/custom_template_store.dart';

final class _FakeInspectorPdfService
    implements PdfRenderService, PdfDocumentInspector {
  @override
  Future<void> clearCache({String? documentId}) async {}

  @override
  Future<void> closeDocument(String documentId) async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<Result<String>> extractPageText(
    String documentId,
    int pageIndex,
  ) async {
    return Success<String>(
      pageIndex == 0
          ? 'Quantum mechanics wave equation introduction.'
          : 'Hamiltonian operator derivation.',
    );
  }

  @override
  Future<Result<List<PdfOutlineEntry>>> loadOutline(String documentId) async {
    return const Success<List<PdfOutlineEntry>>(<PdfOutlineEntry>[
      PdfOutlineEntry(title: 'Chapter 1: Wave', pageIndex: 0, level: 0),
      PdfOutlineEntry(title: '1.1 Hamiltonian', pageIndex: 1, level: 1),
    ]);
  }

  @override
  Future<Result<PdfDocumentInfo>> openFile(
    String filePath, {
    String? password,
  }) async =>
      throw UnimplementedError();

  @override
  Future<Result<PdfRenderedPage>> renderPage(
    PdfRenderRequest request, {
    CancellationToken? cancellationToken,
  }) async =>
      throw UnimplementedError();
}

final class _MemFs implements FileSystemService {
  final Map<String, String> files = <String, String>{};

  @override
  Future<bool> directoryExists(String path) async => true;

  @override
  Future<Result<void>> ensureDirectory(String path) async =>
      const Success<void>(null);

  @override
  Future<bool> fileExists(String path) async => files.containsKey(path);

  @override
  Future<Result<String>> getAppSupportDirectory() async =>
      const Success<String>('/mem/support');

  @override
  Future<Result<String>> getCacheDirectory() async =>
      const Success<String>('/mem/cache');

  @override
  Future<Result<String>> getDefaultDocumentsDirectory() async =>
      const Success<String>('/mem/docs');

  @override
  Future<Result<Uint8List>> readBytes(String path) async =>
      const Failure<Uint8List>(
        FileSystemError(message: 'Empty', recoverySuggestion: 'None'),
      );

  @override
  Future<Result<String>> readString(String path) async {
    final v = files[path];
    if (v == null) {
      return const Failure<String>(
        FileSystemError(message: 'Missing', recoverySuggestion: 'None'),
      );
    }
    return Success<String>(v);
  }

  @override
  Future<Result<void>> writeStringAtomically(
    String path,
    String contents,
  ) async {
    files[path] = contents;
    return const Success<void>(null);
  }
}

void main() {
  test('JsonAnnotationCodec round-trips InkDocument bookmarks cleanly', () {
    final now = DateTime.utc(2026, 12, 7, 12);
    final doc = InkDocument(
      id: 'doc_bm',
      title: 'Bookmarked Book',
      kind: DocumentKind.customNotebook,
      pages: const <NotebookPage>[
        NotebookPage(id: 'p1', index: 0),
        NotebookPage(id: 'p2', index: 1),
      ],
      bookmarks: <DocumentBookmark>[
        DocumentBookmark(
          id: 'b1',
          pageIndex: 1,
          label: 'Important Theorem',
          createdAt: now,
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );

    final encoded = JsonAnnotationCodec.encodeManifest(doc);
    final decoded = JsonAnnotationCodec.decodeManifest(
      encoded,
      projectPath: '/tmp/book.inkdesk',
      annotationsByPage: const <String, List<AnnotationObject>>{},
    );

    expect(decoded.bookmarks, hasLength(1));
    expect(decoded.bookmarks.first.pageIndex, 1);
    expect(decoded.bookmarks.first.label, 'Important Theorem');
    expect(decoded.isPageBookmarked(1), isTrue);
    expect(decoded.isPageBookmarked(0), isFalse);
  });

  test('DocumentSearchService finds annotation text, page notes, PDF text, and outline',
      () async {
    final now = DateTime.utc(2026, 12, 7);
    final doc = InkDocument(
      id: 'doc_search',
      title: 'Physics Notes',
      kind: DocumentKind.pdfNotebook,
      sourcePdfPath: '/tmp/physics.pdf',
      pages: <NotebookPage>[
        NotebookPage(
          id: 'p1',
          index: 0,
          notes: 'Review Schrodinger equation',
          annotations: <AnnotationObject>[
            TextAnnotation(
              id: 't1',
              pageId: 'p1',
              opacity: 1,
              bounds: const Rect.fromLTWH(10, 10, 120, 40),
              zOrder: 0,
              createdAt: now,
              updatedAt: now,
              text: 'Key equation reminder',
            ),
          ],
        ),
        const NotebookPage(id: 'p2', index: 1),
      ],
      createdAt: now,
      updatedAt: now,
    );

    final searchService = DocumentSearchService(
      pdfRenderService: _FakeInspectorPdfService(),
    );

    final hits = await searchService.search(
      document: doc,
      query: 'equation',
      pdfSessionId: 'sess-1',
    );
    expect(hits.map((h) => h.source), containsAll([
      SearchMatchSource.annotationText,
      SearchMatchSource.pageNotes,
      SearchMatchSource.pdfText,
    ]));

    final outline = await searchService.loadOutline('sess-1');
    expect(outline.valueOrNull, hasLength(2));
    expect(outline.valueOrNull![1].level, 1);
    expect(outline.valueOrNull![1].pageIndex, 1);
  });

  test('CustomTemplateController persists and deletes saved custom templates',
      () async {
    final fs = _MemFs();
    final container = ProviderContainer(
      overrides: [fileSystemServiceProvider.overrideWithValue(fs)],
    );
    addTearDown(container.dispose);

    final controller =
        container.read(customTemplateControllerProvider.notifier);
    final saved = await controller.saveFromPage(
      name: 'Dark Cornell Study',
      page: const NotebookPage(
        id: 'p1',
        index: 0,
        template: PageTemplateKind.cornell,
        backgroundPreset: PageBackgroundPreset.darkGray,
        backgroundColorValue: 0xFF1E293B,
      ),
    );

    expect(container.read(customTemplateControllerProvider), hasLength(1));
    expect(saved.name, 'Dark Cornell Study');
    expect(saved.templateKind, PageTemplateKind.cornell);

    await controller.deleteTemplate(saved.id);
    expect(container.read(customTemplateControllerProvider), isEmpty);
  });
}
