import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/app/app.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';
import 'package:inkdesk/storage/autosave_service.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:inkdesk/storage/local_project_store.dart';
import 'package:material_ui/material_ui.dart';

final class _MemFs implements FileSystemService {
  final Map<String, String> files = <String, String>{};
  final Set<String> dirs = <String>{'/mem/support', '/mem/docs', '/mem/cache'};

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
  testWidgets(
      'HomeScreen shows Wacom Setup onboarding dialog and crash recovery banner',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fs = _MemFs();
    final store = LocalProjectStore(fs);
    final autosave = AutosaveRecoveryService(fileSystem: fs, projectStore: store);
    final now = DateTime.now().toUtc();
    await autosave.writeRecoverySnapshot(
      InkDocument(
        id: 'crash_doc',
        title: 'Interrupted Sketch',
        kind: DocumentKind.customNotebook,
        pages: const <NotebookPage>[
          NotebookPage(id: 'p1', index: 0, width: 600, height: 800),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          fileSystemServiceProvider.overrideWithValue(fs),
          settingsRepositoryProvider
              .overrideWithValue(InMemorySettingsRepository()),
          stylusInputAdapterProvider
              .overrideWithValue(const FlutterPointerStylusAdapter()),
        ],
        child: const InkDeskApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Wacom onboarding modal works through all 3 steps.
    await tester.tap(find.text('Wacom Setup'));
    await tester.pumpAndSettle();
    expect(find.text('Wacom & Stylus Quick Setup'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Live Pen Pressure & Palm Rejection Test'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Recommended Wacom Center Profile'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Verify Crash Recovery banner appears and recovers interrupted notebook.
    expect(find.text('Recover Unsaved Session: Interrupted Sketch'), findsOneWidget);
    await tester.tap(find.text('Recover'));
    await tester.pumpAndSettle();

    expect(find.text('Interrupted Sketch'), findsOneWidget);
  });
}
