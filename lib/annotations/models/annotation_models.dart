import 'dart:ui' show Rect;

import 'package:inkdesk/ink/models/ink_models.dart';

/// Geometric shape variants supported by [ShapeAnnotation].
enum ShapeKind {
  /// Axis-aligned or rotated rectangle.
  rectangle,

  /// Ellipse / circle.
  ellipse,

  /// Straight line segment.
  line,

  /// Directional arrow.
  arrow,

  /// Multi-vertex closed polygon.
  polygon,

  /// Freeform closed shape.
  freeform,
}

/// Horizontal alignment for [TextAnnotation] blocks.
enum TextBoxAlignment {
  /// Left-aligned text.
  left,

  /// Centered text.
  center,

  /// Right-aligned text.
  right,
}

/// Sealed base class for all page-scoped vector and media annotations.
sealed class AnnotationObject {
  /// Creates an [AnnotationObject].
  const AnnotationObject({
    required this.id,
    required this.pageId,
    required this.zOrder,
    required this.bounds,
    required this.opacity,
    required this.createdAt,
    required this.updatedAt,
    this.rotationRadians = 0.0,
    this.groupId,
  });

  /// Unique annotation identifier.
  final String id;

  /// Owning page identifier.
  final String pageId;

  /// Stacking index within the page's annotation list.
  final int zOrder;

  /// Axis-aligned bounding rectangle in page coordinates.
  final Rect bounds;

  /// Opacity in `[0.0, 1.0]`.
  final double opacity;

  /// Rotation around [bounds] center in radians.
  final double rotationRadians;

  /// Optional parent group identifier.
  final String? groupId;

  /// Creation timestamp in UTC.
  final DateTime createdAt;

  /// Last update timestamp in UTC.
  final DateTime updatedAt;
}

/// Annotation wrapping a vector [InkStroke].
final class StrokeAnnotation extends AnnotationObject {
  /// Creates a [StrokeAnnotation].
  StrokeAnnotation({required this.stroke})
      : super(
          id: stroke.id,
          pageId: stroke.pageId,
          zOrder: stroke.zOrder,
          bounds: stroke.bounds,
          opacity: stroke.opacity,
          createdAt: stroke.createdAt,
          updatedAt: stroke.updatedAt,
        );

  /// Underlying vector stroke payload.
  final InkStroke stroke;
}

/// Editable text box annotation stored in page coordinates.
final class TextAnnotation extends AnnotationObject {
  /// Creates a [TextAnnotation].
  const TextAnnotation({
    required super.id,
    required super.pageId,
    required super.zOrder,
    required super.bounds,
    required super.opacity,
    required super.createdAt,
    required super.updatedAt,
    required this.text,
    this.fontFamily = 'Segoe UI',
    this.fontSize = 14.0,
    this.colorValue = 0xFF0F172A,
    this.backgroundColorValue,
    this.alignment = TextBoxAlignment.left,
    this.isBold = false,
    this.isItalic = false,
    this.isUnderline = false,
    super.rotationRadians,
    super.groupId,
  });

  /// Plain text content.
  final String text;

  /// Font family name.
  final String fontFamily;

  /// Font size in page points.
  final double fontSize;

  /// Text ARGB color.
  final int colorValue;

  /// Optional ARGB background fill color.
  final int? backgroundColorValue;

  /// Text alignment inside [bounds].
  final TextBoxAlignment alignment;

  /// Bold toggle.
  final bool isBold;

  /// Italic toggle.
  final bool isItalic;

  /// Underline toggle.
  final bool isUnderline;

  /// Returns a copy with overridden properties.
  TextAnnotation copyWith({
    String? id,
    String? pageId,
    int? zOrder,
    Rect? bounds,
    double? opacity,
    double? rotationRadians,
    String? groupId,
    bool clearGroupId = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? text,
    String? fontFamily,
    double? fontSize,
    int? colorValue,
    int? backgroundColorValue,
    bool clearBackground = false,
    TextBoxAlignment? alignment,
    bool? isBold,
    bool? isItalic,
    bool? isUnderline,
  }) {
    return TextAnnotation(
      id: id ?? this.id,
      pageId: pageId ?? this.pageId,
      zOrder: zOrder ?? this.zOrder,
      bounds: bounds ?? this.bounds,
      opacity: opacity ?? this.opacity,
      rotationRadians: rotationRadians ?? this.rotationRadians,
      groupId: clearGroupId ? null : (groupId ?? this.groupId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      text: text ?? this.text,
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      colorValue: colorValue ?? this.colorValue,
      backgroundColorValue: clearBackground
          ? null
          : (backgroundColorValue ?? this.backgroundColorValue),
      alignment: alignment ?? this.alignment,
      isBold: isBold ?? this.isBold,
      isItalic: isItalic ?? this.isItalic,
      isUnderline: isUnderline ?? this.isUnderline,
    );
  }
}

/// Vector geometric shape annotation.
final class ShapeAnnotation extends AnnotationObject {
  /// Creates a [ShapeAnnotation].
  const ShapeAnnotation({
    required super.id,
    required super.pageId,
    required super.zOrder,
    required super.bounds,
    required super.opacity,
    required super.createdAt,
    required super.updatedAt,
    required this.shapeKind,
    this.strokeColorValue = 0xFF1E293B,
    this.strokeWidth = 2.0,
    this.fillColorValue,
    this.fillOpacity = 0.0,
    this.vertices = const <InkPoint>[],
    super.rotationRadians,
    super.groupId,
  });

  /// Shape type.
  final ShapeKind shapeKind;

  /// Border stroke ARGB color.
  final int strokeColorValue;

  /// Border stroke width in page points.
  final double strokeWidth;

  /// Optional interior fill ARGB color.
  final int? fillColorValue;

  /// Interior fill opacity in `[0.0, 1.0]`.
  final double fillOpacity;

  /// Optional explicit vertices for polygons and freeform shapes.
  final List<InkPoint> vertices;

  /// Returns a copy with overridden properties.
  ShapeAnnotation copyWith({
    String? id,
    String? pageId,
    int? zOrder,
    Rect? bounds,
    double? opacity,
    double? rotationRadians,
    String? groupId,
    bool clearGroupId = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    ShapeKind? shapeKind,
    int? strokeColorValue,
    double? strokeWidth,
    int? fillColorValue,
    bool clearFill = false,
    double? fillOpacity,
    List<InkPoint>? vertices,
  }) {
    return ShapeAnnotation(
      id: id ?? this.id,
      pageId: pageId ?? this.pageId,
      zOrder: zOrder ?? this.zOrder,
      bounds: bounds ?? this.bounds,
      opacity: opacity ?? this.opacity,
      rotationRadians: rotationRadians ?? this.rotationRadians,
      groupId: clearGroupId ? null : (groupId ?? this.groupId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      shapeKind: shapeKind ?? this.shapeKind,
      strokeColorValue: strokeColorValue ?? this.strokeColorValue,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      fillColorValue: clearFill ? null : (fillColorValue ?? this.fillColorValue),
      fillOpacity: fillOpacity ?? this.fillOpacity,
      vertices: vertices ?? this.vertices,
    );
  }
}

/// Embedded local image annotation referencing a project asset file.
final class ImageAnnotation extends AnnotationObject {
  /// Creates an [ImageAnnotation].
  const ImageAnnotation({
    required super.id,
    required super.pageId,
    required super.zOrder,
    required super.bounds,
    required super.opacity,
    required super.createdAt,
    required super.updatedAt,
    required this.assetRelativePath,
    required this.naturalWidth,
    required this.naturalHeight,
    super.rotationRadians,
    super.groupId,
  });

  /// Relative path inside the `.inkdesk` project `assets/` folder.
  final String assetRelativePath;

  /// Intrinsic pixel width of the image asset.
  final int naturalWidth;

  /// Intrinsic pixel height of the image asset.
  final int naturalHeight;

  /// Returns a copy with overridden properties.
  ImageAnnotation copyWith({
    String? id,
    String? pageId,
    int? zOrder,
    Rect? bounds,
    double? opacity,
    double? rotationRadians,
    String? groupId,
    bool clearGroupId = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? assetRelativePath,
    int? naturalWidth,
    int? naturalHeight,
  }) {
    return ImageAnnotation(
      id: id ?? this.id,
      pageId: pageId ?? this.pageId,
      zOrder: zOrder ?? this.zOrder,
      bounds: bounds ?? this.bounds,
      opacity: opacity ?? this.opacity,
      rotationRadians: rotationRadians ?? this.rotationRadians,
      groupId: clearGroupId ? null : (groupId ?? this.groupId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      assetRelativePath: assetRelativePath ?? this.assetRelativePath,
      naturalWidth: naturalWidth ?? this.naturalWidth,
      naturalHeight: naturalHeight ?? this.naturalHeight,
    );
  }
}
