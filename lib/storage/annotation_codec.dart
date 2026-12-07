import 'dart:convert';
import 'dart:ui' show Rect;

import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/storage/migrations/manifest_migrator.dart';

/// Versioned JSON codec for `.inkdesk` project manifests, pages, and vector
/// annotations with forward-compatible schema validation.
abstract final class JsonAnnotationCodec {
  /// Encodes a document manifest (metadata + ordered page headers without
  /// heavy per-page stroke payloads) to formatted JSON.
  static String encodeManifest(InkDocument document) {
    final map = <String, Object?>{
      'schemaVersion': document.schemaVersion,
      'id': document.id,
      'title': document.title,
      'kind': document.kind.name,
      'sourcePdfPath': document.sourcePdfPath,
      'createdAt': document.createdAt.toUtc().toIso8601String(),
      'updatedAt': document.updatedAt.toUtc().toIso8601String(),
      'isInfiniteCanvas': document.isInfiniteCanvas,
      'bookmarks': document.bookmarks
          .map(
            (b) => <String, Object?>{
              'id': b.id,
              'pageIndex': b.pageIndex,
              'label': b.label,
              'createdAt': b.createdAt.toUtc().toIso8601String(),
            },
          )
          .toList(),
      'pages': document.pages.map(_encodePageHeader).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  /// Decodes a `manifest.json` string and pairs it with decoded per-page
  /// annotation lists keyed by `pageId`.
  static InkDocument decodeManifest(
    String rawJson, {
    required String projectPath,
    required Map<String, List<AnnotationObject>> annotationsByPage,
  }) {
    final rawDecoded = jsonDecode(rawJson);
    if (rawDecoded is! Map<String, Object?>) {
      throw const CorruptProjectError(
        message: 'Project manifest is not a valid JSON object.',
        recoverySuggestion:
            'Check whether manifest.json was corrupted or restore from a backup.',
      );
    }

    final decoded = ManifestMigrator.migrateToLatest(rawDecoded);
    final schemaVersion =
        (decoded['schemaVersion'] as num?)?.toInt() ??
        AppConstants.projectSchemaVersion;

    final id = decoded['id'];
    final title = decoded['title'];
    final kindName = decoded['kind'];
    final rawPages = decoded['pages'];
    if (id is! String ||
        title is! String ||
        kindName is! String ||
        rawPages is! List<Object?>) {
      throw CorruptProjectError(
        message: 'Project manifest is missing required fields.',
        recoverySuggestion: 'Open a backup snapshot or recreate the project.',
        foundSchemaVersion: schemaVersion,
      );
    }

    final kind = DocumentKind.values.firstWhere(
      (k) => k.name == kindName,
      orElse: () => DocumentKind.customNotebook,
    );

    final createdAt =
        DateTime.tryParse(decoded['createdAt'] as String? ?? '') ??
        DateTime.now().toUtc();
    final updatedAt =
        DateTime.tryParse(decoded['updatedAt'] as String? ?? '') ?? createdAt;

    final pages = <NotebookPage>[];
    for (var i = 0; i < rawPages.length; i++) {
      final rawPage = rawPages[i];
      if (rawPage is! Map<String, Object?>) {
        throw CorruptProjectError(
          message: 'Invalid page entry at index $i in manifest.',
          recoverySuggestion: 'Restore manifest.json from a backup.',
          foundSchemaVersion: schemaVersion,
        );
      }
      final page = _decodePageHeader(rawPage, fallbackIndex: i);
      final annotations =
          annotationsByPage[page.id] ?? const <AnnotationObject>[];
      pages.add(page.copyWith(annotations: annotations));
    }

    final rawBookmarks = decoded['bookmarks'];
    final bookmarks = <DocumentBookmark>[];
    if (rawBookmarks is List<Object?>) {
      for (final item in rawBookmarks) {
        if (item is Map<String, Object?>) {
          final bId = item['id'];
          final bPage = item['pageIndex'];
          final bLabel = item['label'];
          if (bId is String && bPage is num && bLabel is String) {
            bookmarks.add(
              DocumentBookmark(
                id: bId,
                pageIndex: bPage.toInt(),
                label: bLabel,
                createdAt:
                    DateTime.tryParse(item['createdAt'] as String? ?? '') ??
                    createdAt.toUtc(),
              ),
            );
          }
        }
      }
    }

    return InkDocument(
      id: id,
      title: title,
      kind: kind,
      sourcePdfPath: decoded['sourcePdfPath'] as String?,
      projectPath: projectPath,
      pages: pages,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
      schemaVersion: schemaVersion,
      isInfiniteCanvas: decoded['isInfiniteCanvas'] as bool? ?? false,
      bookmarks: bookmarks,
    );
  }

  /// Encodes all annotations for a single [NotebookPage].
  static String encodePageAnnotations(NotebookPage page) {
    final payload = <String, Object?>{
      'schemaVersion': AppConstants.projectSchemaVersion,
      'pageId': page.id,
      'annotations': page.annotations.map(_encodeAnnotation).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Decodes a `pages/<pageId>.json` payload into typed [AnnotationObject]s.
  static List<AnnotationObject> decodePageAnnotations(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, Object?>) {
      throw const CorruptProjectError(
        message: 'Page annotation file is not a valid JSON object.',
        recoverySuggestion: 'Verify the .inkdesk/pages folder integrity.',
      );
    }
    final rawList = decoded['annotations'];
    if (rawList is! List<Object?>) {
      return const <AnnotationObject>[];
    }
    final result = <AnnotationObject>[];
    for (final item in rawList) {
      if (item is Map<String, Object?>) {
        final parsed = _decodeAnnotation(item);
        if (parsed != null) {
          result.add(parsed);
        }
      }
    }
    return result;
  }

  static Map<String, Object?> _encodePageHeader(NotebookPage page) {
    return <String, Object?>{
      'id': page.id,
      'index': page.index,
      'width': page.width,
      'height': page.height,
      'rotationDegrees': page.rotation.degrees,
      'backgroundPreset': page.backgroundPreset.name,
      'backgroundColorValue': page.backgroundColorValue,
      'template': page.template.name,
      'rulingSpacing': page.rulingSpacing,
      'margin': <String, Object?>{
        'left': page.margin.left,
        'top': page.margin.top,
        'right': page.margin.right,
        'bottom': page.margin.bottom,
      },
      'notes': page.notes,
      'tags': page.tags,
    };
  }

  static NotebookPage _decodePageHeader(
    Map<String, Object?> json, {
    required int fallbackIndex,
  }) {
    final id = json['id'] as String? ?? 'page-$fallbackIndex';
    final index = (json['index'] as num?)?.toInt() ?? fallbackIndex;
    final width = (json['width'] as num?)?.toDouble() ?? AppConstants.a4WidthPt;
    final height =
        (json['height'] as num?)?.toDouble() ?? AppConstants.a4HeightPt;
    final rotationDeg = (json['rotationDegrees'] as num?)?.toInt() ?? 0;
    final rotation = PageRotation.values.firstWhere(
      (r) => r.degrees == rotationDeg,
      orElse: () => PageRotation.deg0,
    );
    final presetName = json['backgroundPreset'] as String?;
    final preset = PageBackgroundPreset.values.firstWhere(
      (p) => p.name == presetName,
      orElse: () => PageBackgroundPreset.white,
    );
    final bgColor =
        (json['backgroundColorValue'] as num?)?.toInt() ?? preset.defaultArgb;
    final templateName = json['template'] as String?;
    final template = PageTemplateKind.values.firstWhere(
      (t) => t.name == templateName,
      orElse: () => PageTemplateKind.blank,
    );
    final rulingSpacing = (json['rulingSpacing'] as num?)?.toDouble() ?? 24;
    final rawMargin = json['margin'];
    final margin = rawMargin is Map<String, Object?>
        ? PageMargin(
            left: (rawMargin['left'] as num?)?.toDouble() ?? 48,
            top: (rawMargin['top'] as num?)?.toDouble() ?? 56,
            right: (rawMargin['right'] as num?)?.toDouble() ?? 48,
            bottom: (rawMargin['bottom'] as num?)?.toDouble() ?? 48,
          )
        : const PageMargin();

    final rawTags = json['tags'];
    final tags = rawTags is List<Object?>
        ? rawTags.whereType<String>().toList()
        : const <String>[];

    return NotebookPage(
      id: id,
      index: index,
      width: width,
      height: height,
      rotation: rotation,
      backgroundPreset: preset,
      backgroundColorValue: bgColor,
      template: template,
      rulingSpacing: rulingSpacing,
      margin: margin,
      notes: json['notes'] as String?,
      tags: tags,
    );
  }

  static Map<String, Object?> _encodeAnnotation(AnnotationObject annotation) {
    return switch (annotation) {
      StrokeAnnotation(:final stroke) => <String, Object?>{
          'type': 'stroke',
          'id': stroke.id,
          'pageId': stroke.pageId,
          'toolType': stroke.toolType.name,
          'colorValue': stroke.colorValue,
          'baseWidth': stroke.baseWidth,
          'opacity': stroke.opacity,
          'blendMode': stroke.blendMode,
          'zOrder': stroke.zOrder,
          'createdAt': stroke.createdAt.toUtc().toIso8601String(),
          'updatedAt': stroke.updatedAt.toUtc().toIso8601String(),
          'bounds': _encodeRect(stroke.bounds),
          'rawPoints': stroke.rawPoints.map(_encodePoint).toList(),
          'smoothedPoints': stroke.smoothedPoints.map(_encodePoint).toList(),
          'author': stroke.author,
          'tags': stroke.tags,
        },
      TextAnnotation() => <String, Object?>{
          'type': 'text',
          'id': annotation.id,
          'pageId': annotation.pageId,
          'zOrder': annotation.zOrder,
          'bounds': _encodeRect(annotation.bounds),
          'opacity': annotation.opacity,
          'rotationRadians': annotation.rotationRadians,
          'createdAt': annotation.createdAt.toUtc().toIso8601String(),
          'updatedAt': annotation.updatedAt.toUtc().toIso8601String(),
          'text': annotation.text,
          'fontFamily': annotation.fontFamily,
          'fontSize': annotation.fontSize,
          'colorValue': annotation.colorValue,
          'backgroundColorValue': annotation.backgroundColorValue,
          'alignment': annotation.alignment.name,
          'isBold': annotation.isBold,
          'isItalic': annotation.isItalic,
          'isUnderline': annotation.isUnderline,
        },
      ShapeAnnotation() => <String, Object?>{
          'type': 'shape',
          'id': annotation.id,
          'pageId': annotation.pageId,
          'zOrder': annotation.zOrder,
          'bounds': _encodeRect(annotation.bounds),
          'opacity': annotation.opacity,
          'rotationRadians': annotation.rotationRadians,
          'createdAt': annotation.createdAt.toUtc().toIso8601String(),
          'updatedAt': annotation.updatedAt.toUtc().toIso8601String(),
          'shapeKind': annotation.shapeKind.name,
          'strokeColorValue': annotation.strokeColorValue,
          'strokeWidth': annotation.strokeWidth,
          'fillColorValue': annotation.fillColorValue,
          'fillOpacity': annotation.fillOpacity,
          'vertices': annotation.vertices.map(_encodePoint).toList(),
        },
      ImageAnnotation() => <String, Object?>{
          'type': 'image',
          'id': annotation.id,
          'pageId': annotation.pageId,
          'zOrder': annotation.zOrder,
          'bounds': _encodeRect(annotation.bounds),
          'opacity': annotation.opacity,
          'rotationRadians': annotation.rotationRadians,
          'createdAt': annotation.createdAt.toUtc().toIso8601String(),
          'updatedAt': annotation.updatedAt.toUtc().toIso8601String(),
          'assetRelativePath': annotation.assetRelativePath,
          'naturalWidth': annotation.naturalWidth,
          'naturalHeight': annotation.naturalHeight,
        },
    };
  }

  static AnnotationObject? _decodeAnnotation(Map<String, Object?> json) {
    final type = json['type'] as String?;
    final id = json['id'] as String?;
    final pageId = json['pageId'] as String?;
    if (type == null || id == null || pageId == null) {
      return null;
    }
    final zOrder = (json['zOrder'] as num?)?.toInt() ?? 0;
    final opacity = (json['opacity'] as num?)?.toDouble() ?? 1;
    final bounds = _decodeRect(json['bounds']);
    final createdAt =
        DateTime.tryParse(json['createdAt'] as String? ?? '') ??
        DateTime.now().toUtc();
    final updatedAt =
        DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? createdAt;

    switch (type) {
      case 'stroke':
        final toolName = json['toolType'] as String?;
        final toolType = InkToolKind.values.firstWhere(
          (t) => t.name == toolName,
          orElse: () => InkToolKind.pen,
        );
        return StrokeAnnotation(
          stroke: InkStroke(
            id: id,
            pageId: pageId,
            toolType: toolType,
            colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF1E293B,
            baseWidth: (json['baseWidth'] as num?)?.toDouble() ?? 2.5,
            opacity: opacity,
            blendMode: json['blendMode'] as String? ?? 'srcOver',
            zOrder: zOrder,
            createdAt: createdAt,
            updatedAt: updatedAt,
            rawPoints: _decodePoints(json['rawPoints']),
            smoothedPoints: _decodePoints(json['smoothedPoints']),
            bounds: bounds,
            author: json['author'] as String?,
          ),
        );
      case 'text':
        final alignName = json['alignment'] as String?;
        return TextAnnotation(
          id: id,
          pageId: pageId,
          zOrder: zOrder,
          bounds: bounds,
          opacity: opacity,
          createdAt: createdAt,
          updatedAt: updatedAt,
          rotationRadians: (json['rotationRadians'] as num?)?.toDouble() ?? 0,
          text: json['text'] as String? ?? '',
          fontFamily: json['fontFamily'] as String? ?? 'Segoe UI',
          fontSize: (json['fontSize'] as num?)?.toDouble() ?? 14,
          colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF0F172A,
          backgroundColorValue:
              (json['backgroundColorValue'] as num?)?.toInt(),
          alignment: TextBoxAlignment.values.firstWhere(
            (a) => a.name == alignName,
            orElse: () => TextBoxAlignment.left,
          ),
          isBold: json['isBold'] as bool? ?? false,
          isItalic: json['isItalic'] as bool? ?? false,
          isUnderline: json['isUnderline'] as bool? ?? false,
        );
      case 'shape':
        final shapeName = json['shapeKind'] as String?;
        return ShapeAnnotation(
          id: id,
          pageId: pageId,
          zOrder: zOrder,
          bounds: bounds,
          opacity: opacity,
          createdAt: createdAt,
          updatedAt: updatedAt,
          rotationRadians: (json['rotationRadians'] as num?)?.toDouble() ?? 0,
          shapeKind: ShapeKind.values.firstWhere(
            (s) => s.name == shapeName,
            orElse: () => ShapeKind.rectangle,
          ),
          strokeColorValue:
              (json['strokeColorValue'] as num?)?.toInt() ?? 0xFF1E293B,
          strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2,
          fillColorValue: (json['fillColorValue'] as num?)?.toInt(),
          fillOpacity: (json['fillOpacity'] as num?)?.toDouble() ?? 0,
          vertices: _decodePoints(json['vertices']),
        );
      case 'image':
        return ImageAnnotation(
          id: id,
          pageId: pageId,
          zOrder: zOrder,
          bounds: bounds,
          opacity: opacity,
          createdAt: createdAt,
          updatedAt: updatedAt,
          rotationRadians: (json['rotationRadians'] as num?)?.toDouble() ?? 0,
          assetRelativePath: json['assetRelativePath'] as String? ?? '',
          naturalWidth: (json['naturalWidth'] as num?)?.toInt() ?? 0,
          naturalHeight: (json['naturalHeight'] as num?)?.toInt() ?? 0,
        );
      default:
        return null;
    }
  }

  static Map<String, Object?> _encodeRect(Rect r) => <String, Object?>{
        'left': r.left,
        'top': r.top,
        'width': r.width,
        'height': r.height,
      };

  static Rect _decodeRect(Object? raw) {
    if (raw is! Map<String, Object?>) {
      return Rect.zero;
    }
    return Rect.fromLTWH(
      (raw['left'] as num?)?.toDouble() ?? 0,
      (raw['top'] as num?)?.toDouble() ?? 0,
      (raw['width'] as num?)?.toDouble() ?? 0,
      (raw['height'] as num?)?.toDouble() ?? 0,
    );
  }

  static Map<String, Object?> _encodePoint(InkPoint pt) => <String, Object?>{
        'x': pt.x,
        'y': pt.y,
        'pressure': pt.pressure,
        'tiltX': pt.tiltX,
        'tiltY': pt.tiltY,
        'orientation': pt.orientation,
        'barrelRotation': pt.barrelRotation,
        'timestampMicros': pt.timestampMicros,
        'pointerKind': pt.pointerKind.name,
        'deviceId': pt.deviceId,
      };

  static List<InkPoint> _decodePoints(Object? raw) {
    if (raw is! List<Object?>) {
      return const <InkPoint>[];
    }
    final points = <InkPoint>[];
    for (final item in raw) {
      if (item is Map<String, Object?>) {
        final kindName = item['pointerKind'] as String?;
        points.add(
          InkPoint(
            x: (item['x'] as num?)?.toDouble() ?? 0,
            y: (item['y'] as num?)?.toDouble() ?? 0,
            pressure: (item['pressure'] as num?)?.toDouble() ?? 0.5,
            tiltX: (item['tiltX'] as num?)?.toDouble() ?? 0,
            tiltY: (item['tiltY'] as num?)?.toDouble() ?? 0,
            orientation: (item['orientation'] as num?)?.toDouble() ?? 0,
            barrelRotation:
                (item['barrelRotation'] as num?)?.toDouble() ?? 0,
            timestampMicros: (item['timestampMicros'] as num?)?.toInt() ?? 0,
            pointerKind: PointerKind.values.firstWhere(
              (k) => k.name == kindName,
              orElse: () => PointerKind.unknown,
            ),
            deviceId: (item['deviceId'] as num?)?.toInt(),
          ),
        );
      }
    }
    return points;
  }
}
