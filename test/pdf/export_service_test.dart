import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/pdf/export/pdf_export_service.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:path/path.dart' as p;

InkDocument _sampleNotebook({String? sourcePdfPath}) {
  final now = DateTime.utc(2026, 12, 7);
  final stroke = InkStroke(
    id: 's1',
    pageId: 'p1',
    toolType: InkToolKind.pen,
    colorValue: 0xFF2563EB,
    baseWidth: 3,
    opacity: 1,
    zOrder: 0,
    createdAt: now,
    updatedAt: now,
    rawPoints: const <InkPoint>[
      InkPoint(
        x: 50,
        y: 50,
        pressure: 0.7,
        timestampMicros: 1,
        pointerKind: PointerKind.stylus,
      ),
      InkPoint(
        x: 200,
        y: 120,
        pressure: 0.9,
        timestampMicros: 2,
        pointerKind: PointerKind.stylus,
      ),
    ],
    smoothedPoints: const <InkPoint>[
      InkPoint(
        x: 50,
        y: 50,
        pressure: 0.7,
        timestampMicros: 1,
        pointerKind: PointerKind.stylus,
      ),
      InkPoint(
        x: 200,
        y: 120,
        pressure: 0.9,
        timestampMicros: 2,
        pointerKind: PointerKind.stylus,
      ),
    ],
    bounds: const Rect.fromLTRB(48, 48, 202, 122),
  );

  return InkDocument(
    id: 'doc-exp',
    title: 'Export Test',
    kind: sourcePdfPath == null
        ? DocumentKind.customNotebook
        : DocumentKind.pdfNotebook,
    sourcePdfPath: sourcePdfPath,
    pages: <NotebookPage>[
      NotebookPage(
        id: 'p1',
        index: 0,
        template: PageTemplateKind.ruledMedium,
        backgroundPreset: PageBackgroundPreset.offWhiteCream,
        backgroundColorValue: 0xFFFAF6EE,
        annotations: <AnnotationObject>[StrokeAnnotation(stroke: stroke)],
      ),
    ],
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('InkDeskExportService', () {
    late Directory tempDir;
    const service = InkDeskExportService();

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('inkdesk_export_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('exports flattened PDF with %PDF header and reports progress', () async {
      final outPath = p.join(tempDir.path, 'out.pdf');
      final progressEvents = <ExportProgress>[];

      final result = await service.exportDocument(
        document: _sampleNotebook(),
        options: ExportOptions(
          outputPath: outPath,
          format: ExportFormat.flattenedPdf,
          pageIndices: const <int>[0],
        ),
        onProgress: progressEvents.add,
      );

      expect(result.isSuccess, isTrue);
      final file = File(outPath);
      expect(await file.exists(), isTrue);
      final bytes = await file.readAsBytes();
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      expect(progressEvents.last.fraction, 1.0);
    });

    test('refuses to overwrite source PDF without explicit confirmation', () async {
      final sourcePath = p.join(tempDir.path, 'original.pdf');
      final result = await service.exportDocument(
        document: _sampleNotebook(sourcePdfPath: sourcePath),
        options: ExportOptions(
          outputPath: sourcePath,
          format: ExportFormat.flattenedPdf,
          pageIndices: const <int>[0],
        ),
      );

      expect(result.isFailure, isTrue);
      expect((result as Failure<String>).error, isA<ExportError>());
    });

    test('honors CancellationToken before saving output', () async {
      final outPath = p.join(tempDir.path, 'cancelled.pdf');
      final token = CancellationToken()..cancel();

      final result = await service.exportDocument(
        document: _sampleNotebook(),
        options: ExportOptions(
          outputPath: outPath,
          format: ExportFormat.flattenedPdf,
          pageIndices: const <int>[0],
        ),
        cancellationToken: token,
      );

      expect(result.isFailure, isTrue);
      final error = (result as Failure<String>).error as ExportError;
      expect(error.wasCancelled, isTrue);
      expect(await File(outPath).exists(), isFalse);
    });

    test('exports per-page PNG images cleanly', () async {
      final pngDir = p.join(tempDir.path, 'pngs');
      final result = await service.exportDocument(
        document: _sampleNotebook(),
        options: ExportOptions(
          outputPath: pngDir,
          format: ExportFormat.pngImages,
          pageIndices: const <int>[0],
          dpi: 72,
        ),
      );

      expect(result.isSuccess, isTrue);
      final pagePng = File(p.join(pngDir, 'page_001.png'));
      expect(await pagePng.exists(), isTrue);
      final bytes = await pagePng.readAsBytes();
      // PNG magic bytes: 89 50 4E 47
      expect(bytes.take(4).toList(), <int>[0x89, 0x50, 0x4E, 0x47]);
    });
  });
}
