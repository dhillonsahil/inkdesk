import 'dart:ui' show Rect;

/// Physical input device kind captured during pointer/stylus events.
enum PointerKind {
  /// Active stylus/pen tip (e.g., Wacom pen, Surface Pen, Apple Pencil).
  stylus,

  /// Inverted stylus eraser tip.
  eraserTip,

  /// Capacitive finger/palm touch.
  touch,

  /// Standard mouse pointer.
  mouse,

  /// Laptop trackpad pointer.
  trackpad,

  /// Fallback when the OS does not classify the pointer.
  unknown,
}

/// Active workspace tool in the ink & annotation engine.
enum InkToolKind {
  /// Pressure-sensitive ink pen.
  pen,

  /// Translucent highlighter pen.
  highlighter,

  /// Stroke or area eraser.
  eraser,

  /// Rectangular or lasso selection tool.
  select,

  /// Canvas navigation / pan tool.
  pan,

  /// Inline text box tool.
  text,

  /// Geometric shape tool.
  shape,

  /// Local image insertion tool.
  image,
}

/// How raw stylus pressure maps to rendered stroke appearance.
enum PressureBehavior {
  /// Ignores pressure and uses [InkToolConfig.baseWidth].
  fixedWidth,

  /// Modulates stroke width using the configured pressure curve.
  pressureWidth,

  /// Modulates stroke opacity while keeping width constant.
  pressureOpacity,

  /// Modulates both width and opacity from normalized pressure.
  pressureWidthAndOpacity,
}

/// User-configurable input filtering and palm rejection policy.
enum InputPolicy {
  /// Only stylus/pen creates strokes; touch and mouse do not draw.
  penOnly,

  /// Stylus and mouse can draw; touch is ignored or pan/zoom only.
  penAndMouse,

  /// Stylus, mouse, and touch can all draw (palm rejection still applies when pen hovers/touches).
  penMouseAndTouch,

  /// Touch drawing explicitly enabled with palm rejection disabled.
  touchDrawingEnabled,

  /// Stylus draws; touch is reserved exclusively for pan and pinch-zoom gestures.
  touchPanZoomOnly,
}

/// A single raw sampled point in page-local coordinates.
final class InkPoint {
  /// Creates an [InkPoint].
  const InkPoint({
    required this.x,
    required this.y,
    required this.pressure,
    required this.timestampMicros,
    required this.pointerKind,
    this.tiltX = 0.0,
    this.tiltY = 0.0,
    this.orientation = 0.0,
    this.barrelRotation = 0.0,
    this.deviceId,
  });

  /// Horizontal position in document page coordinates (72-DPI points).
  final double x;

  /// Vertical position in document page coordinates (72-DPI points).
  final double y;

  /// Normalized pressure in `[0.0, 1.0]`. Falls back to `0.5` if unavailable.
  final double pressure;

  /// X-axis tilt in radians (`[-pi/2, pi/2]`) where supported.
  final double tiltX;

  /// Y-axis tilt in radians (`[-pi/2, pi/2]`) where supported.
  final double tiltY;

  /// Azimuth/orientation angle in radians where supported.
  final double orientation;

  /// Stylus barrel rotation in radians where supported.
  final double barrelRotation;

  /// Monotonic or epoch timestamp in microseconds.
  final int timestampMicros;

  /// Classified input device kind.
  final PointerKind pointerKind;

  /// Platform pointer device identifier when exposed by the OS/driver.
  final int? deviceId;

  /// Returns a copy with overridden fields.
  InkPoint copyWith({
    double? x,
    double? y,
    double? pressure,
    double? tiltX,
    double? tiltY,
    double? orientation,
    double? barrelRotation,
    int? timestampMicros,
    PointerKind? pointerKind,
    int? deviceId,
  }) {
    return InkPoint(
      x: x ?? this.x,
      y: y ?? this.y,
      pressure: pressure ?? this.pressure,
      tiltX: tiltX ?? this.tiltX,
      tiltY: tiltY ?? this.tiltY,
      orientation: orientation ?? this.orientation,
      barrelRotation: barrelRotation ?? this.barrelRotation,
      timestampMicros: timestampMicros ?? this.timestampMicros,
      pointerKind: pointerKind ?? this.pointerKind,
      deviceId: deviceId ?? this.deviceId,
    );
  }
}

/// Configuration for the active pen or highlighter brush.
final class InkToolConfig {
  /// Creates an [InkToolConfig].
  const InkToolConfig({
    this.colorValue = 0xFF1E293B,
    this.baseWidth = 2.5,
    this.minWidth = 0.8,
    this.maxWidth = 6.0,
    this.opacity = 1.0,
    this.pressureBehavior = PressureBehavior.pressureWidth,
    this.pressureGamma = 1.0,
    this.smoothingStrength = 0.45,
    this.straightLineMode = false,
  });

  /// ARGB 32-bit color integer.
  final int colorValue;

  /// Nominal stroke width in page points.
  final double baseWidth;

  /// Minimum width at pressure = 0.
  final double minWidth;

  /// Maximum width at pressure = 1.
  final double maxWidth;

  /// Base stroke opacity in `[0.0, 1.0]`.
  final double opacity;

  /// How stylus pressure maps to width/opacity.
  final PressureBehavior pressureBehavior;

  /// Gamma exponent for pressure response (`<1` softer, `>1` firmer).
  final double pressureGamma;

  /// Smoothing weight in `[0.0, 1.0]`.
  final double smoothingStrength;

  /// Whether Shift or toggle locks strokes to straight lines.
  final bool straightLineMode;

  /// Returns a copy with updated properties.
  InkToolConfig copyWith({
    int? colorValue,
    double? baseWidth,
    double? minWidth,
    double? maxWidth,
    double? opacity,
    PressureBehavior? pressureBehavior,
    double? pressureGamma,
    double? smoothingStrength,
    bool? straightLineMode,
  }) {
    return InkToolConfig(
      colorValue: colorValue ?? this.colorValue,
      baseWidth: baseWidth ?? this.baseWidth,
      minWidth: minWidth ?? this.minWidth,
      maxWidth: maxWidth ?? this.maxWidth,
      opacity: opacity ?? this.opacity,
      pressureBehavior: pressureBehavior ?? this.pressureBehavior,
      pressureGamma: pressureGamma ?? this.pressureGamma,
      smoothingStrength: smoothingStrength ?? this.smoothingStrength,
      straightLineMode: straightLineMode ?? this.straightLineMode,
    );
  }
}

/// Vector-first ink stroke storing raw samples separately from smoothed geometry.
final class InkStroke {
  /// Creates an [InkStroke].
  const InkStroke({
    required this.id,
    required this.pageId,
    required this.toolType,
    required this.colorValue,
    required this.baseWidth,
    required this.opacity,
    required this.zOrder,
    required this.createdAt,
    required this.updatedAt,
    required this.rawPoints,
    required this.smoothedPoints,
    required this.bounds,
    this.blendMode = 'srcOver',
    this.author,
    this.tags = const <String>[],
    this.metadata = const <String, Object?>{},
  });

  /// Unique stroke identifier.
  final String id;

  /// Owning page identifier (`NotebookPage.id`).
  final String pageId;

  /// Tool that created this stroke (`pen` or `highlighter`).
  final InkToolKind toolType;

  /// ARGB 32-bit color integer.
  final int colorValue;

  /// Base stroke width in page-coordinate points.
  final double baseWidth;

  /// Opacity in `[0.0, 1.0]`.
  final double opacity;

  /// Porter-Duff / PDF blend mode identifier (`srcOver`, `multiply`, etc.).
  final String blendMode;

  /// Stacking order within the page annotation layer.
  final int zOrder;

  /// UTC creation timestamp.
  final DateTime createdAt;

  /// UTC last-modification timestamp.
  final DateTime updatedAt;

  /// Unmodified sampled pointer events.
  final List<InkPoint> rawPoints;

  /// Derived smoothed points used for rendering and hit-testing.
  final List<InkPoint> smoothedPoints;

  /// Axis-aligned bounding box in page coordinates.
  final Rect bounds;

  /// Optional author name for local annotation metadata.
  final String? author;

  /// Optional user-defined tags.
  final List<String> tags;

  /// Extensible metadata map for future properties.
  final Map<String, Object?> metadata;

  /// Returns a copy with overridden properties.
  InkStroke copyWith({
    String? id,
    String? pageId,
    InkToolKind? toolType,
    int? colorValue,
    double? baseWidth,
    double? opacity,
    String? blendMode,
    int? zOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<InkPoint>? rawPoints,
    List<InkPoint>? smoothedPoints,
    Rect? bounds,
    String? author,
    List<String>? tags,
    Map<String, Object?>? metadata,
  }) {
    return InkStroke(
      id: id ?? this.id,
      pageId: pageId ?? this.pageId,
      toolType: toolType ?? this.toolType,
      colorValue: colorValue ?? this.colorValue,
      baseWidth: baseWidth ?? this.baseWidth,
      opacity: opacity ?? this.opacity,
      blendMode: blendMode ?? this.blendMode,
      zOrder: zOrder ?? this.zOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rawPoints: rawPoints ?? this.rawPoints,
      smoothedPoints: smoothedPoints ?? this.smoothedPoints,
      bounds: bounds ?? this.bounds,
      author: author ?? this.author,
      tags: tags ?? this.tags,
      metadata: metadata ?? this.metadata,
    );
  }
}
