import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/rendering/object_annotation_renderer.dart';
import 'package:inkdesk/annotations/rendering/page_image_layer.dart';
import 'package:inkdesk/canvas/views/page_template_painter.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/ink/rendering/ink_stroke_renderer.dart';
import 'package:inkdesk/ink/smoothing/pressure_curve.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart' as pdf_lib;
import 'package:pdf/widgets.dart' as pw;

/// Asynchronous [ExportService] producing flattened vector-annotated PDFs
/// and per-page PNG images without ever modifying the immutable source PDF.
final class InkDeskExportService implements ExportService {
  /// Creates an [InkDeskExportService].
  const InkDeskExportService({
    this.pdfRenderService,
    this.stagedAssets,
  });

  /// Optional [PdfRenderService] used to rasterize immutable source PDF pages
  /// when exporting [DocumentKind.pdfNotebook] documents.
  final PdfRenderService? pdfRenderService;

  /// Optional staged image bytes for exporting unsaved local image assets.
  final StagedImageAssets? stagedAssets;

  @override
  Future<Result<String>> exportDocument({
    required InkDocument document,
    required ExportOptions options,
    void Function(ExportProgress progress)? onProgress,
    CancellationToken? cancellationToken,
  }) async {
    if (options.pageIndices.isEmpty) {
      return const Failure<String>(
        ExportError(
          message: 'No pages selected for export.',
          recoverySuggestion: 'Select at least one page to export.',
        ),
      );
    }

    // Protect immutable source PDF from accidental overwrite.
    if (document.sourcePdfPath != null &&
        p.equals(
          p.normalize(options.outputPath),
          p.normalize(document.sourcePdfPath!),
        ) &&
        !options.overwriteConfirmed) {
      return const Failure<String>(
        ExportError(
          message:
              'Cannot overwrite the original source PDF without explicit confirmation.',
          recoverySuggestion:
              'Choose a different destination file name to keep the original PDF intact.',
        ),
      );
    }

    try {
      return switch (options.format) {
        ExportFormat.flattenedPdf => await _exportFlattenedPdf(
            document: document,
            options: options,
            onProgress: onProgress,
            cancellationToken: cancellationToken,
          ),
        ExportFormat.pngImages => await _exportPngImages(
            document: document,
            options: options,
            onProgress: onProgress,
            cancellationToken: cancellationToken,
          ),
      };
    } on Exception catch (e, st) {
      return Failure<String>(
        ExportError(
          message: 'Export failed unexpectedly.',
          recoverySuggestion:
              'Verify disk space and write permissions at ${options.outputPath}.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  Future<Result<String>> _exportFlattenedPdf({
    required InkDocument document,
    required ExportOptions options,
    void Function(ExportProgress progress)? onProgress,
    CancellationToken? cancellationToken,
  }) async {
    final pdfDoc = pw.Document(title: document.title);
    final total = options.pageIndices.length;

    String? sourcePdfSessionId;
    if (document.kind == DocumentKind.pdfNotebook &&
        document.sourcePdfPath != null &&
        pdfRenderService != null) {
      final opened = await pdfRenderService!.openFile(document.sourcePdfPath!);
      if (opened case Failure<PdfDocumentInfo>(:final error, :final stackTrace)) {
        return Failure<String>(error, stackTrace: stackTrace);
      }
      sourcePdfSessionId = (opened as Success<PdfDocumentInfo>).value.documentId;
    }

    try {
      for (var step = 0; step < total; step++) {
        if (cancellationToken?.isCancelled ?? false) {
          return const Failure<String>(
            ExportError(
              message: 'Export cancelled by user.',
              recoverySuggestion: 'No output file was modified.',
              wasCancelled: true,
            ),
          );
        }

        final pageIndex = options.pageIndices[step];
        if (pageIndex < 0 || pageIndex >= document.pages.length) {
          continue;
        }
        final page = document.pages[pageIndex];
        onProgress?.call(
          ExportProgress(
            completedPages: step,
            totalPages: total,
            statusMessage: 'Rendering page ${pageIndex + 1} of ${document.pageCount}…',
          ),
        );

        pw.ImageProvider? backgroundImage;
        if (sourcePdfSessionId != null && pdfRenderService != null) {
          final scale = options.dpi / 72;
          final rendered = await pdfRenderService!.renderPage(
            PdfRenderRequest(
              documentId: sourcePdfSessionId,
              pageIndex: pageIndex,
              targetWidthPx: math.max(1, (page.width * scale).round()),
              targetHeightPx: math.max(1, (page.height * scale).round()),
              devicePixelRatio: 1,
            ),
            cancellationToken: cancellationToken,
          );
          if (rendered case Success<PdfRenderedPage>(:final value)) {
            final rgba = _ensureRgba(value);
            backgroundImage = pw.RawImage(
              bytes: rgba,
              width: value.widthPx,
              height: value.heightPx,
            );
          }
        }

        final isQuarter =
            page.rotation == PageRotation.deg90 ||
            page.rotation == PageRotation.deg270;
        final outWidth = isQuarter ? page.height : page.width;
        final outHeight = isQuarter ? page.width : page.height;

        final imageWidgets = <pw.Widget>[];
        if (options.includeAnnotations) {
          for (final imgAnn in page.annotations.whereType<ImageAnnotation>()) {
            final bytes = await _loadImageBytes(
              document: document,
              annotation: imgAnn,
            );
            if (bytes != null) {
              imageWidgets.add(
                pw.Positioned(
                  left: imgAnn.bounds.left,
                  top: imgAnn.bounds.top,
                  child: pw.Image(
                    pw.MemoryImage(bytes),
                    width: imgAnn.bounds.width,
                    height: imgAnn.bounds.height,
                    fit: pw.BoxFit.fill,
                  ),
                ),
              );
            }
          }
        }

        pdfDoc.addPage(
          pw.Page(
            pageFormat: pdf_lib.PdfPageFormat(outWidth, outHeight),
            margin: pw.EdgeInsets.zero,
            build: (_) {
              return pw.Stack(
                children: [
                  if (backgroundImage != null)
                    pw.Image(
                      backgroundImage,
                      width: outWidth,
                      height: outHeight,
                      fit: pw.BoxFit.fill,
                    ),
                  ...imageWidgets,
                  pw.CustomPaint(
                    size: pdf_lib.PdfPoint(outWidth, outHeight),
                    painter: (canvas, size) {
                      if (backgroundImage == null &&
                          document.kind == DocumentKind.customNotebook) {
                        _paintCustomBackgroundToPdf(canvas, page, size.x, size.y);
                      }

                      if (options.includeAnnotations) {
                        _paintAnnotationsToPdf(canvas, page, size.x, size.y);
                      }
                    },
                  ),
                  if (options.includeAnnotations)
                    for (final txt
                        in page.annotations.whereType<TextAnnotation>())
                      pw.Positioned(
                        left: txt.bounds.left + 6,
                        top: txt.bounds.top + 6,
                        child: pw.SizedBox(
                          width: math.max(12, txt.bounds.width - 12),
                          child: pw.Text(
                            txt.text,
                            style: pw.TextStyle(
                              fontSize: txt.fontSize,
                              color: pdf_lib.PdfColor.fromInt(txt.colorValue),
                              fontWeight: txt.isBold
                                  ? pw.FontWeight.bold
                                  : pw.FontWeight.normal,
                              fontStyle: txt.isItalic
                                  ? pw.FontStyle.italic
                                  : pw.FontStyle.normal,
                              decoration: txt.isUnderline
                                  ? pw.TextDecoration.underline
                                  : pw.TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                ],
              );
            },
          ),
        );

        // Yield cleanly to event loop between pages so UI stays responsive.
        await Future<void>.delayed(Duration.zero);
      }

      if (cancellationToken?.isCancelled ?? false) {
        return const Failure<String>(
          ExportError(
            message: 'Export cancelled by user.',
            recoverySuggestion: 'No output file was modified.',
            wasCancelled: true,
          ),
        );
      }

      final pdfBytes = await pdfDoc.save();
      await _writeBytesAtomically(options.outputPath, pdfBytes);

      onProgress?.call(
        ExportProgress(
          completedPages: total,
          totalPages: total,
          statusMessage: 'Export complete',
        ),
      );
      return Success<String>(options.outputPath);
    } finally {
      if (sourcePdfSessionId != null && pdfRenderService != null) {
        await pdfRenderService!.closeDocument(sourcePdfSessionId);
      }
    }
  }

  Future<Result<String>> _exportPngImages({
    required InkDocument document,
    required ExportOptions options,
    void Function(ExportProgress progress)? onProgress,
    CancellationToken? cancellationToken,
  }) async {
    final outDir = Directory(options.outputPath);
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }

    String? sourcePdfSessionId;
    if (document.kind == DocumentKind.pdfNotebook &&
        document.sourcePdfPath != null &&
        pdfRenderService != null) {
      final opened = await pdfRenderService!.openFile(document.sourcePdfPath!);
      if (opened case Failure<PdfDocumentInfo>(:final error, :final stackTrace)) {
        return Failure<String>(error, stackTrace: stackTrace);
      }
      sourcePdfSessionId = (opened as Success<PdfDocumentInfo>).value.documentId;
    }

    try {
      final total = options.pageIndices.length;
      final scale = options.dpi / 72;

      for (var step = 0; step < total; step++) {
        if (cancellationToken?.isCancelled ?? false) {
          return const Failure<String>(
            ExportError(
              message: 'PNG export cancelled.',
              recoverySuggestion: 'Partial images may remain in output folder.',
              wasCancelled: true,
            ),
          );
        }

        final pageIndex = options.pageIndices[step];
        if (pageIndex < 0 || pageIndex >= document.pages.length) {
          continue;
        }
        final page = document.pages[pageIndex];
        onProgress?.call(
          ExportProgress(
            completedPages: step,
            totalPages: total,
            statusMessage: 'Exporting PNG page ${pageIndex + 1}…',
          ),
        );

        ui.Image? bgUiImage;
        if (sourcePdfSessionId != null && pdfRenderService != null) {
          final rendered = await pdfRenderService!.renderPage(
            PdfRenderRequest(
              documentId: sourcePdfSessionId,
              pageIndex: pageIndex,
              targetWidthPx: math.max(1, (page.width * scale).round()),
              targetHeightPx: math.max(1, (page.height * scale).round()),
              devicePixelRatio: 1,
            ),
            cancellationToken: cancellationToken,
          );
          if (rendered case Success<PdfRenderedPage>(:final value)) {
            bgUiImage = await _decodeUiImage(value);
          }
        }

        final pixelW = math.max(1, (page.width * scale).round());
        final pixelH = math.max(1, (page.height * scale).round());
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)
          ..scale(scale, scale);

        if (bgUiImage != null) {
          canvas.drawImageRect(
            bgUiImage,
            ui.Rect.fromLTWH(
              0,
              0,
              bgUiImage.width.toDouble(),
              bgUiImage.height.toDouble(),
            ),
            ui.Rect.fromLTWH(0, 0, page.width, page.height),
            ui.Paint()..filterQuality = ui.FilterQuality.high,
          );
          bgUiImage.dispose();
        } else {
          PageTemplatePainter(page: page).paint(
            canvas,
            ui.Size(page.width, page.height),
          );
        }

        if (options.includeAnnotations) {
          for (final annotation in page.annotations) {
            switch (annotation) {
              case StrokeAnnotation(:final stroke):
                InkStrokeRenderer.paintStroke(canvas, stroke);
              case ShapeAnnotation():
                ObjectAnnotationRenderer.paintShape(canvas, annotation);
              case TextAnnotation():
                ObjectAnnotationRenderer.paintText(canvas, annotation);
              case ImageAnnotation():
                final imgBytes = await _loadImageBytes(
                  document: document,
                  annotation: annotation,
                );
                if (imgBytes != null) {
                  final uiImg = await _decodeBytesToUiImage(imgBytes);
                  if (uiImg != null) {
                    canvas.drawImageRect(
                      uiImg,
                      ui.Rect.fromLTWH(
                        0,
                        0,
                        uiImg.width.toDouble(),
                        uiImg.height.toDouble(),
                      ),
                      annotation.bounds,
                      ui.Paint()..filterQuality = ui.FilterQuality.high,
                    );
                    uiImg.dispose();
                  }
                }
            }
          }
        }

        final picture = recorder.endRecording();
        final image = await picture.toImage(pixelW, pixelH);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();

        if (byteData != null) {
          final fileName =
              'page_${(pageIndex + 1).toString().padLeft(3, '0')}.png';
          await _writeBytesAtomically(
            p.join(outDir.path, fileName),
            byteData.buffer.asUint8List(),
          );
        }
      }

      onProgress?.call(
        ExportProgress(
          completedPages: total,
          totalPages: total,
          statusMessage: 'PNG export complete',
        ),
      );
      return Success<String>(outDir.path);
    } finally {
      if (sourcePdfSessionId != null && pdfRenderService != null) {
        await pdfRenderService!.closeDocument(sourcePdfSessionId);
      }
    }
  }

  Future<Uint8List?> _loadImageBytes({
    required InkDocument document,
    required ImageAnnotation annotation,
  }) async {
    final staged = stagedAssets?.get(annotation.assetRelativePath);
    if (staged != null) {
      return staged;
    }
    if (document.projectPath != null) {
      final f = File(p.join(document.projectPath!, annotation.assetRelativePath));
      if (await f.exists()) {
        return f.readAsBytes();
      }
    }
    return null;
  }

  static Future<ui.Image?> _decodeBytesToUiImage(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } on Exception {
      return null;
    }
  }

  static Future<ui.Image> _decodeUiImage(PdfRenderedPage page) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      page.rgbaBytes,
      page.widthPx,
      page.heightPx,
      page.pixelOrder == PdfPixelOrder.bgra8888
          ? ui.PixelFormat.bgra8888
          : ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  static Uint8List _ensureRgba(PdfRenderedPage page) {
    if (page.pixelOrder == PdfPixelOrder.rgba8888) {
      return page.rgbaBytes;
    }
    final bgra = page.rgbaBytes;
    final rgba = Uint8List(bgra.length);
    for (var i = 0; i + 3 < bgra.length; i += 4) {
      rgba[i] = bgra[i + 2];
      rgba[i + 1] = bgra[i + 1];
      rgba[i + 2] = bgra[i];
      rgba[i + 3] = bgra[i + 3];
    }
    return rgba;
  }

  static void _paintCustomBackgroundToPdf(
    pdf_lib.PdfGraphics canvas,
    NotebookPage page,
    double outW,
    double outH,
  ) {
    final bg = pdf_lib.PdfColor.fromInt(page.backgroundColorValue);
    canvas
      ..setFillColor(bg)
      ..drawRect(0, 0, outW, outH)
      ..fillPath();

    if (page.template == PageTemplateKind.blank ||
        page.template == PageTemplateKind.custom) {
      return;
    }

    final isDark = ui.Color(page.backgroundColorValue).computeLuminance() < 0.35;
    final lineColor = isDark
        ? const pdf_lib.PdfColor(1, 1, 1, 0.2)
        : const pdf_lib.PdfColor.fromInt(0xFFCBD5E1);
    final spacing = PageTemplatePainter.spacingForTemplate(page);

    canvas
      ..setStrokeColor(lineColor)
      ..setLineWidth(0.6);

    switch (page.template) {
      case PageTemplateKind.ruledNarrow:
      case PageTemplateKind.ruledMedium:
      case PageTemplateKind.ruledWide:
      case PageTemplateKind.cornell:
        for (var y = page.margin.top;
            y <= page.height - page.margin.bottom;
            y += spacing) {
          final p1 = _mapPagePoint(0, y, page);
          final p2 = _mapPagePoint(page.width, y, page);
          canvas.drawLine(p1.dx, outH - p1.dy, p2.dx, outH - p2.dy);
        }
        canvas.strokePath();
      case PageTemplateKind.graph:
        for (var x = 0.0; x <= page.width; x += spacing) {
          final p1 = _mapPagePoint(x, 0, page);
          final p2 = _mapPagePoint(x, page.height, page);
          canvas.drawLine(p1.dx, outH - p1.dy, p2.dx, outH - p2.dy);
        }
        for (var y = 0.0; y <= page.height; y += spacing) {
          final p1 = _mapPagePoint(0, y, page);
          final p2 = _mapPagePoint(page.width, y, page);
          canvas.drawLine(p1.dx, outH - p1.dy, p2.dx, outH - p2.dy);
        }
        canvas.strokePath();
      case PageTemplateKind.dotGrid:
        canvas.setFillColor(lineColor);
        for (var y = page.margin.top / 2;
            y <= page.height - page.margin.top / 2;
            y += spacing) {
          for (var x = page.margin.left / 2;
              x <= page.width - page.margin.left / 2;
              x += spacing) {
            final pt = _mapPagePoint(x, y, page);
            canvas.drawEllipse(pt.dx, outH - pt.dy, 0.8, 0.8);
          }
        }
        canvas.fillPath();
      case PageTemplateKind.blank:
      case PageTemplateKind.custom:
        break;
    }
  }

  static void _paintAnnotationsToPdf(
    pdf_lib.PdfGraphics canvas,
    NotebookPage page,
    double outW,
    double outH,
  ) {
    for (final annotation in page.annotations) {
      if (annotation case StrokeAnnotation(:final stroke)) {
        final points = stroke.smoothedPoints.isNotEmpty
            ? stroke.smoothedPoints
            : stroke.rawPoints;
        if (points.isEmpty) {
          continue;
        }
        final argb = stroke.colorValue;
        final r = ((argb >> 16) & 0xFF) / 255.0;
        final g = ((argb >> 8) & 0xFF) / 255.0;
        final b = (argb & 0xFF) / 255.0;
        final color = pdf_lib.PdfColor(r, g, b, stroke.opacity.clamp(0.05, 1.0));

        canvas
          ..saveContext()
          ..setGraphicState(
            pdf_lib.PdfGraphicState(opacity: stroke.opacity.clamp(0.05, 1.0)),
          )
          ..setStrokeColor(color)
          ..setLineCap(pdf_lib.PdfLineCap.round)
          ..setLineJoin(pdf_lib.PdfLineJoin.round);

        if (points.length == 1) {
          final p0 = _mapPagePoint(points.first.x, points.first.y, page);
          canvas
            ..setFillColor(color)
            ..drawEllipse(p0.dx, outH - p0.dy, stroke.baseWidth * 0.5, stroke.baseWidth * 0.5)
            ..fillPath()
            ..restoreContext();
          continue;
        }

        final config = InkToolConfig(
          colorValue: stroke.colorValue,
          baseWidth: stroke.baseWidth,
          minWidth: stroke.baseWidth * 0.35,
          maxWidth: stroke.baseWidth * 1.65,
          opacity: stroke.opacity,
        );

        for (var i = 0; i < points.length - 1; i++) {
          final a = _mapPagePoint(points[i].x, points[i].y, page);
          final bPt = _mapPagePoint(points[i + 1].x, points[i + 1].y, page);
          final width = stroke.toolType == InkToolKind.highlighter
              ? stroke.baseWidth
              : (PressureCurve.widthForPoint(points[i], config) +
                      PressureCurve.widthForPoint(points[i + 1], config)) *
                  0.5;
          canvas
            ..setLineWidth(width)
            ..drawLine(a.dx, outH - a.dy, bPt.dx, outH - bPt.dy)
            ..strokePath();
        }

        canvas.restoreContext();
      } else if (annotation case final ShapeAnnotation shape) {
        final b = shape.bounds;
        final strokeColor = pdf_lib.PdfColor.fromInt(shape.strokeColorValue);
        canvas
          ..saveContext()
          ..setStrokeColor(strokeColor)
          ..setLineWidth(shape.strokeWidth);

        switch (shape.shapeKind) {
          case ShapeKind.rectangle:
            final tl = _mapPagePoint(b.left, b.top, page);
            final br = _mapPagePoint(b.right, b.bottom, page);
            final minX = math.min(tl.dx, br.dx);
            final minY = math.min(outH - tl.dy, outH - br.dy);
            canvas
              ..drawRect(minX, minY, (br.dx - tl.dx).abs(), (tl.dy - br.dy).abs())
              ..strokePath();
          case ShapeKind.ellipse:
            final c = _mapPagePoint(b.center.dx, b.center.dy, page);
            canvas
              ..drawEllipse(c.dx, outH - c.dy, b.width * 0.5, b.height * 0.5)
              ..strokePath();
          case ShapeKind.line:
          case ShapeKind.arrow:
            final p1 = shape.vertices.length >= 2
                ? _mapPagePoint(
                    shape.vertices.first.x,
                    shape.vertices.first.y,
                    page,
                  )
                : _mapPagePoint(b.left, b.top, page);
            final p2 = shape.vertices.length >= 2
                ? _mapPagePoint(
                    shape.vertices.last.x,
                    shape.vertices.last.y,
                    page,
                  )
                : _mapPagePoint(b.right, b.bottom, page);
            canvas
              ..drawLine(p1.dx, outH - p1.dy, p2.dx, outH - p2.dy)
              ..strokePath();
          case ShapeKind.polygon:
          case ShapeKind.freeform:
            final tl = _mapPagePoint(b.left, b.top, page);
            final br = _mapPagePoint(b.right, b.bottom, page);
            canvas
              ..drawRect(
                math.min(tl.dx, br.dx),
                math.min(outH - tl.dy, outH - br.dy),
                (br.dx - tl.dx).abs(),
                (tl.dy - br.dy).abs(),
              )
              ..strokePath();
        }
        canvas.restoreContext();
      }
    }
  }

  static ui.Offset _mapPagePoint(double x, double y, NotebookPage page) {
    return switch (page.rotation) {
      PageRotation.deg0 => ui.Offset(x, y),
      PageRotation.deg90 => ui.Offset(page.height - y, x),
      PageRotation.deg180 => ui.Offset(page.width - x, page.height - y),
      PageRotation.deg270 => ui.Offset(y, page.width - x),
    };
  }

  static Future<void> _writeBytesAtomically(
    String path,
    Uint8List bytes,
  ) async {
    final target = File(path);
    if (!await target.parent.exists()) {
      await target.parent.create(recursive: true);
    }
    final tmp = File('$path.tmp.${DateTime.now().microsecondsSinceEpoch}');
    await tmp.writeAsBytes(bytes, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    await tmp.rename(path);
  }
}
