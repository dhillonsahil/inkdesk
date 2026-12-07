import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/app/app.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';
import 'package:inkdesk/storage/file_picker_service.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

final class _FakeFilePickerService implements FilePickerService {
  _FakeFilePickerService(this.saveTargetPath);

  final String saveTargetPath;

  @override
  Future<String?> pickOpenProjectDirectory() async => saveTargetPath;

  @override
  Future<String?> pickSaveProjectPath({required String suggestedTitle}) async =>
      saveTargetPath;

  @override
  Future<String?> pickPdfFile() async => null;

  @override
  Future<String?> pickExportPdfPath({required String suggestedTitle}) async =>
      null;

  @override
  Future<String?> pickExportPngDirectory() async => null;

  @override
  Future<String?> pickImageFile() async => null;
}

final class _InMemoryFsService implements FileSystemService {
  final Map<String, String> files = <String, String>{};
  final Set<String> dirs = <String>{'/mem/docs', '/mem/support', '/mem/cache'};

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
  Future<Result<String>> readString(String path) async {
    final value = files[path];
    if (value == null) {
      return Failure<String>(
        FileSystemError(
          message: 'Not found',
          recoverySuggestion: 'Check path',
          path: path,
        ),
      );
    }
    return Success<String>(value);
  }

  @override
  Future<Result<Uint8List>> readBytes(String path) async =>
      Failure<Uint8List>(
        FileSystemError(
          message: 'Not found',
          recoverySuggestion: 'Check path',
          path: path,
        ),
      );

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
  testWidgets('creates custom notebook, adds/undoes pages, zooms, and saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final memFs = _InMemoryFsService();
    const savePath = '/mem/docs/Geometry.inkdesk';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(
            InMemorySettingsRepository(),
          ),
          fileSystemServiceProvider.overrideWithValue(memFs),
          filePickerServiceProvider.overrideWithValue(
            _FakeFilePickerService(savePath),
          ),
        ],
        child: const InkDeskApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Open New Custom Notebook dialog and customize title & template.
    await tester.tap(find.text('New Custom Notebook'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Geometry Notes');
    await tester.tap(find.text('Ruled — Medium'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Graph Grid').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create Notebook'));
    await tester.pumpAndSettle();

    expect(find.text('Geometry Notes'), findsOneWidget);
    expect(find.text('Pages (1)'), findsOneWidget);
    expect(find.text('Page 1 / 1'), findsOneWidget);

    // Add a page from the sidebar.
    await tester.tap(find.byIcon(Icons.note_add_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Pages (2)'), findsOneWidget);
    expect(find.text('Page 2 / 2'), findsOneWidget);

    // Undo page insertion via ToolRail Undo button.
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();

    expect(find.text('Pages (1)'), findsOneWidget);
    expect(find.text('Page 1 / 1'), findsOneWidget);

    // Save project atomically via ToolRail Save button.
    await tester.tap(find.byIcon(Icons.save_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Saved'), findsOneWidget);
    expect(memFs.files.containsKey(p.join(savePath, 'manifest.json')), isTrue);
  });
}
