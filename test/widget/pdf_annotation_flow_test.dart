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
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';
import 'package:inkdesk/storage/file_picker_service.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

final class _FakePdfRenderService implements PdfRenderService {
  @override
  Future<void> clearCache({String? documentId}) async {}

  @override
  Future<void> closeDocument(String documentId) async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<Result<PdfDocumentInfo>> openFile(
    String filePath, {
    String? password,
  }) async {
    if (filePath.endsWith('locked.pdf') && password != 'secret') {
      return const Failure<PdfDocumentInfo>(
        PdfLoadError(
          message: 'This PDF is password-protected.',
          recoverySuggestion: 'Enter password.',
          isPasswordProtected: true,
        ),
      );
    }
    return Success<PdfDocumentInfo>(
      PdfDocumentInfo(
        documentId: 'pdf-session-1',
        filePath: filePath,
        pageCount: 2,
        title: 'Research Paper',
        pages: const <PdfPageDescriptor>[
          PdfPageDescriptor(pageIndex: 0, widthPoints: 595, heightPoints: 842),
          PdfPageDescriptor(pageIndex: 1, widthPoints: 595, heightPoints: 842),
        ],
      ),
    );
  }

  @override
  Future<Result<PdfRenderedPage>> renderPage(
    PdfRenderRequest request, {
    CancellationToken? cancellationToken,
  }) async {
    // 2x2 white RGBA pixels.
    final pixels = Uint8List.fromList(
      List<int>.filled(2 * 2 * 4, 255),
    );
    return Success<PdfRenderedPage>(
      PdfRenderedPage(
        pageIndex: request.pageIndex,
        widthPx: 2,
        heightPx: 2,
        rgbaBytes: pixels,
        renderGeneration: request.renderGeneration,
      ),
    );
  }
}

final class _FakePdfPicker implements FilePickerService {
  _FakePdfPicker(this.pdfPath, this.saveProjectPath);

  final String pdfPath;
  final String saveProjectPath;

  @override
  Future<String?> pickExportPdfPath({required String suggestedTitle}) async =>
      null;

  @override
  Future<String?> pickExportPngDirectory() async => null;

  @override
  Future<String?> pickOpenProjectDirectory() async => saveProjectPath;

  @override
  Future<String?> pickPdfFile() async => pdfPath;

  @override
  Future<String?> pickSaveProjectPath({required String suggestedTitle}) async =>
      saveProjectPath;

  @override
  Future<String?> pickImageFile() async => null;
}

final class _InMemFs implements FileSystemService {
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
    final val = files[path];
    if (val == null) {
      return Failure<String>(
        FileSystemError(
          message: 'Not found',
          recoverySuggestion: 'Check path',
          path: path,
        ),
      );
    }
    return Success<String>(val);
  }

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
    files[path] = contents;
    return const Success<void>(null);
  }
}

void main() {
  testWidgets('unlocks password PDF, draws annotation over PDF, and saves .inkdesk project', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final memFs = _InMemFs();
    late ProviderContainer container;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(
            InMemorySettingsRepository(),
          ),
          fileSystemServiceProvider.overrideWithValue(memFs),
          pdfRenderServiceProvider.overrideWithValue(_FakePdfRenderService()),
          filePickerServiceProvider.overrideWithValue(
            _FakePdfPicker('/tmp/locked.pdf', '/mem/docs/Paper.inkdesk'),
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

    await tester.tap(find.text('Open PDF File'));
    await tester.pumpAndSettle();

    // Password prompt appears for locked.pdf.
    expect(find.text('Password-Protected PDF'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'secret');
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();

    expect(find.text('Research Paper'), findsOneWidget);
    expect(find.text('Page 1 / 2'), findsOneWidget);

    final canvasRect = tester.getRect(find.byType(InteractiveCanvasViewport));
    final pen = await tester.startGesture(
      canvasRect.center - const Offset(50, 10),
      kind: PointerDeviceKind.stylus,
    );
    await pen.moveTo(canvasRect.center + const Offset(50, 10));
    await pen.up();
    await tester.pumpAndSettle();

    final doc = container.read(documentControllerProvider).activeDocument!;
    expect(doc.kind, DocumentKind.pdfNotebook);
    expect(doc.sourcePdfPath, '/tmp/locked.pdf');
    expect(doc.pages.first.annotations.length, 1);

    // Save project separately without touching /tmp/locked.pdf.
    await tester.tap(find.byIcon(Icons.save_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Saved'), findsOneWidget);
    expect(
      memFs.files.containsKey(p.join('/mem/docs/Paper.inkdesk', 'manifest.json')),
      isTrue,
    );
  });
}
