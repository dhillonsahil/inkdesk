import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/storage/autosave_service.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:inkdesk/storage/local_project_store.dart';
import 'package:path/path.dart' as p;

final class _MemFs implements FileSystemService {
  final Map<String, String> files = <String, String>{};
  final Set<String> dirs = <String>{'/mem/support', '/mem/docs'};

  @override
  Future<bool> directoryExists(String path) async => dirs.contains(path);

  @override
  Future<Result<void>> ensureDirectory(String path) async {
    dirs.add(path);
    return const Success<void>(null);
  }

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
  test('AutosaveRecoveryService writes, lists, restores, and clears snapshots',
      () async {
    final fs = _MemFs();
    final store = LocalProjectStore(fs);
    final autosave = AutosaveRecoveryService(
      fileSystem: fs,
      projectStore: store,
    );

    final now = DateTime.now().toUtc();
    final doc = InkDocument(
      id: 'doc_recover_1',
      title: 'Unsaved Lecture Notes',
      kind: DocumentKind.customNotebook,
      projectPath: '/mem/docs/Lecture.inkdesk',
      pages: const <NotebookPage>[
        NotebookPage(id: 'p1', index: 0, width: 600, height: 800),
      ],
      createdAt: now,
      updatedAt: now,
      saveState: SaveState.unsavedChanges,
    );

    final written = await autosave.writeRecoverySnapshot(doc);
    expect(written.isSuccess, isTrue);

    final pending = await autosave.listPendingRecoveries();
    expect(pending, hasLength(1));
    expect(pending.first.title, 'Unsaved Lecture Notes');

    final restored = await autosave.restoreSnapshot(pending.first);
    expect(restored.isSuccess, isTrue);
    expect(restored.valueOrNull!.title, 'Unsaved Lecture Notes');
    expect(restored.valueOrNull!.projectPath, '/mem/docs/Lecture.inkdesk');
    expect(restored.valueOrNull!.saveState, SaveState.unsavedChanges);

    await autosave.clearRecovery(doc.id);
    expect(await autosave.listPendingRecoveries(), isEmpty);
  });

  test('LocalProjectStore writes .bak backup and recovers if manifest corrupts',
      () async {
    final fs = _MemFs();
    final store = LocalProjectStore(fs);
    final now = DateTime.now().toUtc();
    const projectDir = '/mem/docs/BackupTest.inkdesk';

    final docV1 = InkDocument(
      id: 'doc_bak',
      title: 'Backup Safe Note',
      kind: DocumentKind.customNotebook,
      projectPath: projectDir,
      pages: const <NotebookPage>[
        NotebookPage(id: 'p1', index: 0, width: 600, height: 800),
      ],
      createdAt: now,
      updatedAt: now,
    );

    // Save twice so manifest.json.bak is generated from v1.
    await store.writeProject(docV1, projectDir);
    await store.writeProject(docV1.copyWith(title: 'Updated Title'), projectDir);

    // Corrupt primary manifest.json.
    fs.files[p.join(projectDir, 'manifest.json')] = '{broken json!!!';

    final recovered = await store.readProject(projectDir);
    expect(recovered.isSuccess, isTrue);
    expect(recovered.valueOrNull!.title, 'Backup Safe Note');
  });
}
