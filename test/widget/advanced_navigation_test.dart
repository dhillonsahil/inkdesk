import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/app/app.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets(
      'Bookmarks tab, Search tab, and Custom Templates work end-to-end locally',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fs = _MemFs();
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

    final container = ProviderScope.containerOf(
      tester.element(find.byType(InkDeskApp)),
    );

    await tester.tap(find.text('New Custom Notebook'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Notebook'));
    await tester.pumpAndSettle();

    final docController = container.read(documentControllerProvider.notifier)
      ..insertPage(afterIndex: 0);
    await tester.pumpAndSettle();

    final now = DateTime.now().toUtc();
    final page2 = container.read(documentControllerProvider).activeDocument!.pages[1];
    docController.insertAnnotations(
      description: 'Add text note',
      pageId: page2.id,
      annotations: <AnnotationObject>[
        TextAnnotation(
          id: 'txt-nav-1',
          pageId: page2.id,
          opacity: 1,
          bounds: const Rect.fromLTWH(20, 20, 140, 40),
          zOrder: 0,
          createdAt: now,
          updatedAt: now,
          text: 'Thermodynamics Entropy Summary',
        ),
      ],
    );
    await tester.pumpAndSettle();

    // Bookmark Page 2 via header button and verify in Bookmarks sidebar tab.
    await tester.tap(find.byTooltip('Bookmark Page'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Bookmarks'));
    await tester.pumpAndSettle();
    expect(find.text('Bookmarks (1)'), findsOneWidget);
    expect(find.text('Page 2'), findsWidgets);

    // Search for "Entropy" in Search tab and jump to result.
    await tester.tap(find.byTooltip('Search Document'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Entropy');
    await tester.pumpAndSettle();
    expect(find.text('Page 2 • Text Note'), findsOneWidget);

    await tester.tap(find.text('Page 2 • Text Note'));
    await tester.pumpAndSettle();
    expect(container.read(workspaceControllerProvider).currentPageIndex, 1);

    // Open Properties Panel and save current page as a custom template.
    await tester.tap(find.byTooltip('Toggle Properties Panel'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save as Custom Template'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save as Custom Template'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
      'My Ruled Preset',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('My Ruled Preset'), findsOneWidget);
  });
}
