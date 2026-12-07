import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/app/app.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:material_ui/material_ui.dart';

final class _InMemoryFileSystemService implements FileSystemService {
  final Map<String, String> _files = <String, String>{};
  final Set<String> _dirs = <String>{'/mem/docs', '/mem/support', '/mem/cache'};

  @override
  Future<bool> directoryExists(String path) async => _dirs.contains(path);

  @override
  Future<Result<void>> ensureDirectory(String path) async {
    _dirs.add(path);
    return const Success<void>(null);
  }

  @override
  Future<bool> fileExists(String path) async => _files.containsKey(path);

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
    final value = _files[path];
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
    _files[path] = contents;
    return const Success<void>(null);
  }
}

void main() {
  Widget buildTestApp() {
    return ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(
          InMemorySettingsRepository(),
        ),
        fileSystemServiceProvider.overrideWithValue(
          _InMemoryFileSystemService(),
        ),
      ],
      child: const InkDeskApp(),
    );
  }

  testWidgets('launches HomeScreen and navigates across workspaces & settings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    expect(find.text('InkDesk'), findsOneWidget);
    expect(find.text('PDF Annotation Workspace'), findsOneWidget);
    expect(find.text('Custom Notebook'), findsOneWidget);

    await tester.tap(find.text('New Custom Notebook'));
    await tester.pumpAndSettle();

    expect(find.text('Create Notebook'), findsOneWidget);
    await tester.tap(find.text('Create Notebook'));
    await tester.pumpAndSettle();

    expect(find.text('Untitled Notebook'), findsOneWidget);
    expect(find.text('Tool: Pen'), findsOneWidget);
    expect(find.text('Input: Pen Only'), findsOneWidget);

    // Toggle fullscreen and verify floating Exit Fullscreen control restores bars.
    await tester.tap(find.byIcon(Icons.fullscreen));
    await tester.pumpAndSettle();
    expect(find.text('Exit Fullscreen (Esc)'), findsOneWidget);
    await tester.tap(find.text('Exit Fullscreen (Esc)'));
    await tester.pumpAndSettle();
    expect(find.text('Untitled Notebook'), findsOneWidget);

    // Select Eraser from the tool rail and verify status bar reflects change.
    await tester.tap(find.byIcon(Icons.auto_fix_normal_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Tool: Eraser'), findsOneWidget);

    // Navigate to Settings and press Back -> returns to the active notebook!
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();
    expect(find.text('General'), findsWidgets);

    await tester.tap(find.text('Pen & Wacom'));
    await tester.pumpAndSettle();
    expect(find.text('Pen & Wacom Tablet'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.text('Untitled Notebook'), findsOneWidget);
  });
}
