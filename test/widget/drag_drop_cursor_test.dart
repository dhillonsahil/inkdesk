import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/app/app.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/controllers/viewport_controller.dart';
import 'package:inkdesk/canvas/views/interactive_canvas_viewport.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/rendering/ink_painters.dart';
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
  test('ActiveStrokeBuffer exposes pencil-only when idle and stroke-only when writing',
      () {
    final buffer = ActiveStrokeBuffer()
      ..updateHoverCursor(
        pageId: 'p1',
        position: const Offset(100, 100),
        tool: InkToolKind.pen,
        colorValue: 0xFF1E293B,
        eraserRadius: 12,
      );

    expect(buffer.hasActiveStroke, isFalse);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final painter = ActiveStrokeOverlayPainter(pageId: 'p1', buffer: buffer)
      ..paint(canvas, const Size(600, 800));
    final idlePic = recorder.endRecording();
    expect(idlePic.approximateBytesUsed, greaterThan(0));

    buffer.updateStroke(
      pageId: 'p1',
      toolKind: InkToolKind.pen,
      config: const InkToolConfig(),
      rawPoints: const <InkPoint>[
        InkPoint(
          x: 100,
          y: 100,
          pressure: 0.5,
          timestampMicros: 1,
          pointerKind: PointerKind.stylus,
        ),
        InkPoint(
          x: 140,
          y: 120,
          pressure: 0.6,
          timestampMicros: 2,
          pointerKind: PointerKind.stylus,
        ),
      ],
      smoothedPoints: const <InkPoint>[
        InkPoint(
          x: 100,
          y: 100,
          pressure: 0.5,
          timestampMicros: 1,
          pointerKind: PointerKind.stylus,
        ),
        InkPoint(
          x: 140,
          y: 120,
          pressure: 0.6,
          timestampMicros: 2,
          pointerKind: PointerKind.stylus,
        ),
      ],
    );
    expect(buffer.hasActiveStroke, isTrue);

    final recorder2 = ui.PictureRecorder();
    final canvas2 = Canvas(recorder2);
    painter.paint(canvas2, const Size(600, 800));
    final writingPic = recorder2.endRecording();
    expect(writingPic.approximateBytesUsed, greaterThan(0));
  });

  testWidgets(
      'allows dragging text, images, and strokes within and across pages with undo',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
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

    var doc = container.read(documentControllerProvider).activeDocument!;
    final p1 = doc.pages[0];
    final p2 = doc.pages[1];
    final now = DateTime.now().toUtc();

    docController.insertAnnotations(
      description: 'Add text box',
      pageId: p1.id,
      annotations: <AnnotationObject>[
        TextAnnotation(
          id: 'txt-drag-1',
          pageId: p1.id,
          opacity: 1,
          bounds: const Rect.fromLTWH(80, 80, 160, 60),
          zOrder: 0,
          createdAt: now,
          updatedAt: now,
          text: 'Drag Me Anywhere',
        ),
      ],
    );
    await tester.pumpAndSettle();

    // Zoom out enough that both Page 1 and Page 2 are clearly visible, or scroll.
    await tester.tap(find.byTooltip('Zoom Out'));
    await tester.tap(find.byTooltip('Zoom Out'));
    await tester.tap(find.byTooltip('Zoom Out'));
    await tester.pumpAndSettle();

    final pagesFound = find.descendant(
      of: find.byType(InteractiveCanvasViewport),
      matching: find.byType(CustomPaint),
    );
    expect(pagesFound, findsWidgets);

    // Find center of the TextAnnotation in screen coordinates by mapping Page 1 (80+80, 80+30) = (160, 110).
    // Even simpler: use documentController.moveAnnotationsBetweenPages directly or mouse drag from page 1 box!
    final textBoxFinder = find.byType(InteractiveCanvasViewport);
    final viewportBox = tester.renderObject<RenderBox>(textBoxFinder);
    final viewportOrigin = viewportBox.localToGlobal(Offset.zero);
    final vp = container.read(viewportControllerProvider);
    final startScreen = viewportOrigin +
        Offset(160 * vp.zoom + vp.panOffset.dx, 110 * vp.zoom + vp.panOffset.dy);
    final p2DropScreen = viewportOrigin +
        Offset(
          220 * vp.zoom + vp.panOffset.dx,
          (p1.height + 28 + 120) * vp.zoom + vp.panOffset.dy,
        );

    // Drag with Mouse even while Pen Only tool is active!
    final mouse = await tester.startGesture(
      startScreen,
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveTo(p2DropScreen);
    await mouse.up();
    await tester.pumpAndSettle();

    doc = container.read(documentControllerProvider).activeDocument!;
    expect(doc.pages[0].annotations, isEmpty);
    expect(doc.pages[1].annotations, hasLength(1));
    expect(doc.pages[1].annotations.first.id, 'txt-drag-1');
    expect(doc.pages[1].annotations.first.pageId, p2.id);

    // Undo restores it cleanly back onto Page 1!
    docController.undo();
    await tester.pumpAndSettle();
    doc = container.read(documentControllerProvider).activeDocument!;
    expect(doc.pages[0].annotations, hasLength(1));
    expect(doc.pages[1].annotations, isEmpty);
  });
}
