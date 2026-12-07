import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/documents/repositories/document_repository.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';

final class _SequentialIdGenerator implements IdGenerator {
  int _counter = 0;

  @override
  String nextId() => 'id-${++_counter}';
}

final class _FakeDocumentRepository implements DocumentRepository {
  InkDocument? lastSaved;

  @override
  Future<Result<InkDocument>> createCustomNotebook({
    required String title,
    PageTemplateKind template = PageTemplateKind.blank,
    PageBackgroundPreset background = PageBackgroundPreset.white,
  }) async {
    final now = DateTime.utc(2026, 12, 7);
    return Success<InkDocument>(
      InkDocument(
        id: 'repo-doc',
        title: title,
        kind: DocumentKind.customNotebook,
        pages: <NotebookPage>[
          NotebookPage(
            id: 'repo-p1',
            index: 0,
            template: template,
            backgroundPreset: background,
            backgroundColorValue: background.defaultArgb,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  @override
  Future<Result<List<RecentDocumentEntry>>> listRecentDocuments({
    int limit = 25,
  }) async =>
      const Success<List<RecentDocumentEntry>>(<RecentDocumentEntry>[]);

  @override
  Future<Result<InkDocument>> openPdfDocument(
    String pdfPath, {
    String? password,
  }) async =>
      throw UnimplementedError();

  @override
  Future<Result<InkDocument>> openProject(String projectPath) async =>
      throw UnimplementedError();

  @override
  Future<Result<void>> removeRecentDocument(String documentId) async =>
      const Success<void>(null);

  @override
  Future<Result<InkDocument>> saveDocument(InkDocument document) async {
    lastSaved = document.copyWith(
      projectPath: '/tmp/notebook.inkdesk',
      saveState: SaveState.saved,
    );
    return Success<InkDocument>(lastSaved!);
  }

  @override
  Future<Result<InkDocument>> saveDocumentAs(
    InkDocument document,
    String destinationPath,
  ) async {
    lastSaved = document.copyWith(
      projectPath: destinationPath,
      saveState: SaveState.saved,
    );
    return Success<InkDocument>(lastSaved!);
  }
}

void main() {
  group('DocumentController', () {
    late ProviderContainer container;
    late _FakeDocumentRepository repo;

    setUp(() {
      repo = _FakeDocumentRepository();
      container = ProviderContainer(
        overrides: [
          idGeneratorProvider.overrideWithValue(_SequentialIdGenerator()),
          documentRepositoryProvider.overrideWithValue(repo),
          settingsRepositoryProvider.overrideWithValue(
            InMemorySettingsRepository(),
          ),
        ],
      );
    });

    tearDown(() => container.dispose());

    test('creates notebook and supports insert, duplicate, reorder, rotate, undo/redo', () async {
      final controller = container.read(documentControllerProvider.notifier);

      await controller.createCustomNotebook(
        title: 'Physics Notes',
        template: PageTemplateKind.graph,
      );

      var doc = container.read(documentControllerProvider).activeDocument!;
      expect(doc.title, 'Physics Notes');
      expect(doc.pageCount, 1);
      expect(doc.pages.first.template, PageTemplateKind.graph);

      // Insert a second page.
      controller.insertPage(
        afterIndex: 0,
        template: PageTemplateKind.dotGrid,
      );
      doc = container.read(documentControllerProvider).activeDocument!;
      expect(doc.pageCount, 2);
      expect(doc.pages[1].template, PageTemplateKind.dotGrid);
      expect(doc.pages[1].index, 1);

      // Duplicate page 0 -> now 3 pages: [graph, graph, dotGrid].
      controller.duplicatePage(0);
      doc = container.read(documentControllerProvider).activeDocument!;
      expect(doc.pageCount, 3);
      expect(doc.pages[1].template, PageTemplateKind.graph);
      expect(doc.pages[2].template, PageTemplateKind.dotGrid);

      // Reorder page 2 to index 0 -> [dotGrid, graph, graph].
      controller.reorderPage(2, 0);
      doc = container.read(documentControllerProvider).activeDocument!;
      expect(doc.pages.first.template, PageTemplateKind.dotGrid);
      expect(doc.pages[0].index, 0);
      expect(doc.pages[2].index, 2);

      // Rotate page 0 clockwise.
      controller.rotatePage(0);
      doc = container.read(documentControllerProvider).activeDocument!;
      expect(doc.pages.first.rotation, PageRotation.deg90);

      // Undo rotation and reorder.
      controller
        ..undo()
        ..undo();
      doc = container.read(documentControllerProvider).activeDocument!;
      expect(doc.pages.first.template, PageTemplateKind.graph);
      expect(doc.pages[2].template, PageTemplateKind.dotGrid);

      // Redo reorder.
      controller.redo();
      doc = container.read(documentControllerProvider).activeDocument!;
      expect(doc.pages.first.template, PageTemplateKind.dotGrid);
    });

    test('refuses deleting the last remaining page and persists saves', () async {
      final controller = container.read(documentControllerProvider.notifier);
      await controller.createCustomNotebook(title: 'Single Page');

      controller.deletePage(0);
      expect(
        container.read(documentControllerProvider).activeDocument!.pageCount,
        1,
      );

      final saved = await controller.saveActiveDocument();
      expect(saved.isSuccess, isTrue);
      expect(
        container.read(documentControllerProvider).activeDocument!.saveState,
        SaveState.saved,
      );
      expect(repo.lastSaved?.title, 'Single Page');
    });
  });
}
