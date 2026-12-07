import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/app/app.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/views/interactive_canvas_viewport.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';
import 'package:inkdesk/storage/file_picker_service.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:material_ui/material_ui.dart';

final Uint8List _tinyPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

final class _FakePicker implements FilePickerService {
  _FakePicker(this.imagePath);

  final String imagePath;

  @override
  Future<String?> pickExportPdfPath({required String suggestedTitle}) async =>
      null;

  @override
  Future<String?> pickExportPngDirectory() async => null;

  @override
  Future<String?> pickImageFile() async => imagePath;

  @override
  Future<String?> pickOpenProjectDirectory() async => null;

  @override
  Future<String?> pickPdfFile() async => null;

  @override
  Future<String?> pickSaveProjectPath({required String suggestedTitle}) async =>
      null;
}

final class _MemFs implements FileSystemService {
  _MemFs(this.binaryFiles);

  final Map<String, Uint8List> binaryFiles;

  @override
  Future<bool> directoryExists(String path) async => true;

  @override
  Future<Result<void>> ensureDirectory(String path) async =>
      const Success<void>(null);

  @override
  Future<bool> fileExists(String path) async => binaryFiles.containsKey(path);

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
  Future<Result<Uint8List>> readBytes(String path) async {
    final bytes = binaryFiles[path];
    if (bytes == null) {
      return const Failure<Uint8List>(
        FileSystemError(
          message: 'Not found',
          recoverySuggestion: 'Check path',
        ),
      );
    }
    return Success<Uint8List>(bytes);
  }

  @override
  Future<Result<String>> readString(String path) async => const Failure<String>(
        FileSystemError(
          message: 'Not found',
          recoverySuggestion: 'Check path',
        ),
      );

  @override
  Future<Result<void>> writeStringAtomically(
    String path,
    String contents,
  ) async =>
      const Success<void>(null);
}

void main() {
  testWidgets('creates shape, text box, and inserts local image with undo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const imgPath = '/mem/photo.png';
    late ProviderContainer container;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(
            InMemorySettingsRepository(),
          ),
          stylusInputAdapterProvider.overrideWithValue(
            const FlutterPointerStylusAdapter(),
          ),
          fileSystemServiceProvider.overrideWithValue(
            _MemFs(<String, Uint8List>{imgPath: _tinyPng}),
          ),
          filePickerServiceProvider.overrideWithValue(
            _FakePicker(imgPath),
          ),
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

    // 1. Create a rectangle shape via drag.
    await tester.tap(find.byIcon(Icons.category_outlined));
    await tester.pumpAndSettle();

    final shapeDrag = await tester.startGesture(
      canvasRect.center - const Offset(50, 50),
    );
    await shapeDrag.moveTo(canvasRect.center + const Offset(50, 50));
    await shapeDrag.up();
    await tester.pumpAndSettle();

    var annotations = container
        .read(documentControllerProvider)
        .activeDocument!
        .pages
        .first
        .annotations;
    expect(annotations.length, 1);
    expect(annotations.first, isA<ShapeAnnotation>());

    // 2. Create a Text Box via click + modal dialog.
    await tester.tap(find.byIcon(Icons.text_fields));
    await tester.pumpAndSettle();

    await tester.tapAt(canvasRect.center);
    await tester.pumpAndSettle();

    expect(find.text('Text Annotation'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Hello InkDesk');
    await tester.tap(find.text('Save Text'));
    await tester.pumpAndSettle();

    annotations = container
        .read(documentControllerProvider)
        .activeDocument!
        .pages
        .first
        .annotations;
    expect(annotations.length, 2);
    expect((annotations[1] as TextAnnotation).text, 'Hello InkDesk');

    // 3. Insert local PNG image via DocumentController.insertImageFromFile.
    final pageId = container
        .read(documentControllerProvider)
        .activeDocument!
        .pages
        .first
        .id;
    await tester.runAsync(() async {
      await container
          .read(documentControllerProvider.notifier)
          .insertImageFromFile(pageId: pageId, filePath: imgPath);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    annotations = container
        .read(documentControllerProvider)
        .activeDocument!
        .pages
        .first
        .annotations;
    expect(annotations.length, 3);
    expect(annotations[2], isA<ImageAnnotation>());

    // 4. Undo image insertion.
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();
    annotations = container
        .read(documentControllerProvider)
        .activeDocument!
        .pages
        .first
        .annotations;
    expect(annotations.length, 2);
  });
}
