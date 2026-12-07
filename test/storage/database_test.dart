import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:inkdesk/storage/local_metadata_store.dart';
import 'package:inkdesk/storage/migrations/manifest_migrator.dart';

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
    final value = files[path];
    if (value == null) {
      return const Failure<String>(
        FileSystemError(message: 'Not found', recoverySuggestion: 'None'),
      );
    }
    return Success<String>(value);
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
  test('ManifestMigrator normalizes missing optional keys and rejects future versions',
      () {
    final normalized = ManifestMigrator.migrateToLatest(<String, Object?>{
      'schemaVersion': 1,
      'id': 'd1',
      'title': 'Legacy Note',
      'kind': 'customNotebook',
      'pages': const <Object?>[],
    });
    expect(normalized['isInfiniteCanvas'], isFalse);
    expect(normalized['bookmarks'], isEmpty);

    expect(
      () => ManifestMigrator.migrateToLatest(<String, Object?>{
        'schemaVersion': 999,
      }),
      throwsA(isA<CorruptProjectError>()),
    );
  });

  test('SqliteMetadataStore manages recents & flags with graceful JSON fallback',
      () async {
    final fs = _MemFs();
    final store = SqliteMetadataStore(fileSystem: fs);
    addTearDown(store.dispose);

    final entry1 = RecentDocumentEntry(
      id: 'd1',
      title: 'Calculus PDF',
      kind: DocumentKind.pdfNotebook,
      path: '/mem/docs/Calculus.inkdesk',
      lastOpenedAt: DateTime.utc(2026, 1, 1, 10),
      pageCount: 12,
    );
    final entry2 = RecentDocumentEntry(
      id: 'd2',
      title: 'Physics Notes',
      kind: DocumentKind.customNotebook,
      path: '/mem/docs/Physics.inkdesk',
      lastOpenedAt: DateTime.utc(2026, 1, 2, 10),
      pageCount: 4,
    );

    await store.upsertRecentDocument(entry1);
    await store.upsertRecentDocument(entry2);

    final listRes = await store.listRecentDocuments();
    expect(listRes.isSuccess, isTrue);
    final list = listRes.valueOrNull!;
    expect(list, hasLength(2));
    expect(list.first.id, 'd2');

    await store.removeRecentDocument('d1');
    final afterDelete = (await store.listRecentDocuments()).valueOrNull!;
    expect(afterDelete.map((e) => e.id), equals(['d2']));

    await store.setFlag('wacom_onboarding_done', 'true');
    expect(await store.getFlag('wacom_onboarding_done'), 'true');
  });
}
