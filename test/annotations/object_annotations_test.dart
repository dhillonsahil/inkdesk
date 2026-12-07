import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/rendering/page_image_layer.dart';
import 'package:inkdesk/annotations/selection/annotation_transform.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/pdf/export/pdf_export_service.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/storage/annotation_codec.dart';
import 'package:path/path.dart' as p;

// 1x1 transparent PNG.
final Uint8List _tinyPng = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Text, Shape, and Image annotations', () {
    test('round-trips through JsonAnnotationCodec and transforms cleanly', () {
      final now = DateTime.utc(2026, 12, 7);
      final text = TextAnnotation(
        id: 'txt-1',
        pageId: 'p1',
        zOrder: 0,
        bounds: const Rect.fromLTWH(20, 30, 180, 60),
        opacity: 1,
        createdAt: now,
        updatedAt: now,
        text: 'Theorem 1',
        isBold: true,
        isUnderline: true,
      );
      final shape = ShapeAnnotation(
        id: 'shp-1',
        pageId: 'p1',
        zOrder: 1,
        bounds: const Rect.fromLTWH(50, 120, 140, 80),
        opacity: 0.9,
        createdAt: now,
        updatedAt: now,
        shapeKind: ShapeKind.arrow,
        strokeColorValue: 0xFF2563EB,
      );
      final image = ImageAnnotation(
        id: 'img-1',
        pageId: 'p1',
        zOrder: 2,
        bounds: const Rect.fromLTWH(100, 220, 120, 90),
        opacity: 1,
        createdAt: now,
        updatedAt: now,
        assetRelativePath: 'assets/sample.png',
        naturalWidth: 1,
        naturalHeight: 1,
      );

      final page = NotebookPage(
        id: 'p1',
        index: 0,
        annotations: <AnnotationObject>[text, shape, image],
      );

      final json = JsonAnnotationCodec.encodePageAnnotations(page);
      final decoded = JsonAnnotationCodec.decodePageAnnotations(json);

      expect(decoded, hasLength(3));
      expect((decoded[0] as TextAnnotation).isBold, isTrue);
      expect((decoded[1] as ShapeAnnotation).shapeKind, ShapeKind.arrow);
      expect(
        (decoded[2] as ImageAnnotation).assetRelativePath,
        'assets/sample.png',
      );

      final movedText =
          AnnotationTransformMath.translate(text, const Offset(10, 15))
              as TextAnnotation;
      expect(movedText.bounds.left, 30);
      expect(movedText.bounds.top, 45);
    });

    test('exports text, shapes, and staged images into flattened PDF', () async {
      final tempDir = await Directory.systemTemp.createTemp('inkdesk_m6_');
      addTearDown(() => tempDir.delete(recursive: true));

      final staged = StagedImageAssets()..put('assets/sample.png', _tinyPng);
      final exportService = InkDeskExportService(stagedAssets: staged);

      final now = DateTime.utc(2026, 12, 7);
      final doc = InkDocument(
        id: 'doc-m6',
        title: 'Mixed Objects',
        kind: DocumentKind.customNotebook,
        pages: <NotebookPage>[
          NotebookPage(
            id: 'p1',
            index: 0,
            annotations: <AnnotationObject>[
              TextAnnotation(
                id: 't1',
                pageId: 'p1',
                zOrder: 0,
                bounds: const Rect.fromLTWH(40, 40, 200, 60),
                opacity: 1,
                createdAt: now,
                updatedAt: now,
                text: 'Diagram Label',
                isBold: true,
              ),
              ShapeAnnotation(
                id: 'sh1',
                pageId: 'p1',
                zOrder: 1,
                bounds: const Rect.fromLTWH(40, 120, 150, 90),
                opacity: 1,
                createdAt: now,
                updatedAt: now,
                shapeKind: ShapeKind.ellipse,
              ),
              ImageAnnotation(
                id: 'im1',
                pageId: 'p1',
                zOrder: 2,
                bounds: const Rect.fromLTWH(220, 120, 80, 80),
                opacity: 1,
                createdAt: now,
                updatedAt: now,
                assetRelativePath: 'assets/sample.png',
                naturalWidth: 1,
                naturalHeight: 1,
              ),
            ],
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );

      final outPath = p.join(tempDir.path, 'mixed.pdf');
      final res = await exportService.exportDocument(
        document: doc,
        options: ExportOptions(
          outputPath: outPath,
          format: ExportFormat.flattenedPdf,
          pageIndices: const <int>[0],
        ),
      );

      expect(res.isSuccess, isTrue);
      final bytes = await File(outPath).readAsBytes();
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    });
  });
}
