import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/app/app.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/views/interactive_canvas_viewport.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:material_ui/material_ui.dart';

final class _MemFs implements FileSystemService {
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
  Future<Result<String>> readString(String path) async => Failure<String>(
        FileSystemError(
          message: 'Not found',
          recoverySuggestion: 'Check path',
          path: path,
        ),
      );

  @override
  Future<Result<Uint8List>> readBytes(String path) async => Failure<Uint8List>(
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
  testWidgets('draws pressure stylus stroke, ignores palm touch, erases, and undoes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late ProviderContainer container;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(
            InMemorySettingsRepository(),
          ),
          fileSystemServiceProvider.overrideWithValue(_MemFs()),
        ],
        child: Builder(
          builder: (context) {
            container = ProviderScope.containerOf(context);
            return const InkDeskApp();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Create a Custom Notebook.
    await tester.tap(find.text('New Custom Notebook'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Notebook'));
    await tester.pumpAndSettle();

    final canvasRect = tester.getRect(find.byType(InteractiveCanvasViewport));
    final start = canvasRect.center - const Offset(80, 20);
    final mid = canvasRect.center;
    final end = canvasRect.center + const Offset(80, 20);

    // Draw a stylus stroke.
    final pen = await tester.startGesture(
      start,
      kind: PointerDeviceKind.stylus,
    );
    await pen.moveTo(mid);
    await pen.moveTo(end);
    await pen.up();
    await tester.pumpAndSettle();

    var doc = container.read(documentControllerProvider).activeDocument!;
    expect(doc.pages.first.annotations.length, 1);

    // Attempt accidental palm touch immediately after stylus -> suppressed!
    final touch = await tester.startGesture(
      start + const Offset(0, 40),
    );
    await touch.moveTo(end + const Offset(0, 40));
    await touch.up();
    await tester.pumpAndSettle();

    doc = container.read(documentControllerProvider).activeDocument!;
    expect(doc.pages.first.annotations.length, 1);

    // Switch to Eraser and swipe through the stroke.
    await tester.tap(find.byIcon(Icons.auto_fix_normal_outlined));
    await tester.pumpAndSettle();

    final eraser = await tester.startGesture(
      mid - const Offset(0, 5),
      kind: PointerDeviceKind.stylus,
    );
    await eraser.moveTo(mid + const Offset(0, 5));
    await eraser.up();
    await tester.pumpAndSettle();

    doc = container.read(documentControllerProvider).activeDocument!;
    expect(doc.pages.first.annotations, isEmpty);

    // Undo erase -> stroke returns.
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();

    doc = container.read(documentControllerProvider).activeDocument!;
    expect(doc.pages.first.annotations.length, 1);
  });
}
