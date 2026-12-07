import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/selection/selection_controller.dart';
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

  @override
  Future<bool> directoryExists(String path) async => true;

  @override
  Future<Result<void>> ensureDirectory(String path) async =>
      const Success<void>(null);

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
  testWidgets('selects stroke with marquee, duplicates, recolors, deletes, and undoes', (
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

    await tester.tap(find.text('New Custom Notebook'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Notebook'));
    await tester.pumpAndSettle();

    final canvasRect = tester.getRect(find.byType(InteractiveCanvasViewport));
    final start = canvasRect.center - const Offset(60, 0);
    final end = canvasRect.center + const Offset(60, 0);

    // Draw stroke with stylus.
    final pen = await tester.startGesture(start, kind: PointerDeviceKind.stylus);
    await pen.moveTo(end);
    await pen.up();
    await tester.pumpAndSettle();

    expect(
      container
          .read(documentControllerProvider)
          .activeDocument!
          .pages
          .first
          .annotations
          .length,
      1,
    );

    // Switch to Select tool and drag marquee over the stroke.
    await tester.tap(find.byIcon(Icons.highlight_alt));
    await tester.pumpAndSettle();

    final selectDrag = await tester.startGesture(
      canvasRect.center - const Offset(100, 40),
    );
    await selectDrag.moveTo(canvasRect.center + const Offset(100, 40));
    await selectDrag.up();
    await tester.pumpAndSettle();

    expect(
      container.read(selectionControllerProvider).hasSelection,
      isTrue,
    );

    // Duplicate selection from the ribbon.
    await tester.tap(find.byIcon(Icons.copy_all_outlined));
    await tester.pumpAndSettle();
    expect(
      container
          .read(documentControllerProvider)
          .activeDocument!
          .pages
          .first
          .annotations
          .length,
      2,
    );

    // Recolor duplicated selection to Crimson Red (0xFFDC2626).
    container
        .read(selectionControllerProvider.notifier)
        .restyleSelected(colorValue: 0xFFDC2626);
    await tester.pumpAndSettle();

    final second = container
        .read(documentControllerProvider)
        .activeDocument!
        .pages
        .first
        .annotations
        .last as StrokeAnnotation;
    expect(second.stroke.colorValue, 0xFFDC2626);

    // Delete selection from ribbon, then Undo to restore it.
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(
      container
          .read(documentControllerProvider)
          .activeDocument!
          .pages
          .first
          .annotations
          .length,
      1,
    );

    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();
    expect(
      container
          .read(documentControllerProvider)
          .activeDocument!
          .pages
          .first
          .annotations
          .length,
      2,
    );
  });
}
