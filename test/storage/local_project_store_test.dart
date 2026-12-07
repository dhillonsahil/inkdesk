import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/documents/repositories/local_document_repository.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:inkdesk/storage/local_project_store.dart';
import 'package:path/path.dart' as p;

void main() {
  group('LocalProjectStore & LocalDocumentRepository', () {
    late Directory tempDir;
    late LocalFileSystemService fs;
    late LocalProjectStore store;
    late LocalDocumentRepository repository;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('inkdesk_store_test_');
      fs = LocalFileSystemService(
        documentsDirectoryOverride: p.join(tempDir.path, 'documents'),
        appSupportDirectoryOverride: p.join(tempDir.path, 'support'),
      );
      store = LocalProjectStore(fs);
      repository = LocalDocumentRepository(
        projectStore: store,
        fileSystem: fs,
        idGenerator: const UuidIdGenerator(),
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('round-trips a multi-page custom notebook and indexes recents', () async {
      final created = (await repository.createCustomNotebook(
        title: 'Algorithms',
        template: PageTemplateKind.dotGrid,
        background: PageBackgroundPreset.darkGray,
      ))
          .valueOrNull!;

      final withTwoPages = created.copyWith(
        pages: <NotebookPage>[
          created.pages.first,
          const NotebookPage(
            id: 'page-2',
            index: 1,
            rotation: PageRotation.deg90,
            template: PageTemplateKind.cornell,
            backgroundPreset: PageBackgroundPreset.offWhiteCream,
            backgroundColorValue: 0xFFFAF6EE,
          ),
        ],
      );

      final savedResult = await repository.saveDocument(withTwoPages);
      expect(savedResult.isSuccess, isTrue);
      final saved = savedResult.valueOrNull!;
      expect(saved.projectPath, isNotNull);
      expect(
        await File(p.join(saved.projectPath!, 'manifest.json')).exists(),
        isTrue,
      );

      final reopenedResult = await repository.openProject(saved.projectPath!);
      expect(reopenedResult.isSuccess, isTrue);
      final reopened = reopenedResult.valueOrNull!;
      expect(reopened.title, 'Algorithms');
      expect(reopened.pageCount, 2);
      expect(reopened.pages[0].template, PageTemplateKind.dotGrid);
      expect(reopened.pages[0].backgroundPreset, PageBackgroundPreset.darkGray);
      expect(reopened.pages[1].rotation, PageRotation.deg90);
      expect(reopened.pages[1].template, PageTemplateKind.cornell);

      final recentsResult = await repository.listRecentDocuments();
      expect(recentsResult.isSuccess, isTrue);
      expect(recentsResult.valueOrNull, hasLength(1));
      expect(recentsResult.valueOrNull!.first.title, 'Algorithms');
    });

    test('returns CorruptProjectError on malformed or unsupported manifest', () async {
      final brokenDir = Directory(p.join(tempDir.path, 'broken.inkdesk'));
      await brokenDir.create(recursive: true);
      await File(p.join(brokenDir.path, 'manifest.json')).writeAsString(
        '{"schemaVersion": 999, "id": "x", "title": "Future", "kind": "customNotebook", "pages": []}',
      );

      final result = await store.readProject(brokenDir.path);
      expect(result.isFailure, isTrue);
      final failure = result as Failure<InkDocument>;
      expect(failure.error, isA<CorruptProjectError>());
    });
  });
}
