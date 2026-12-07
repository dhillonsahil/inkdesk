import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';

/// Immutable configuration state for Shapes and Text Box creation tools.
@immutable
final class ObjectToolSettingsState {
  /// Creates an [ObjectToolSettingsState].
  const ObjectToolSettingsState({
    this.shapeKind = ShapeKind.rectangle,
    this.shapeStrokeColorValue = 0xFF1E293B,
    this.shapeStrokeWidth = 2.5,
    this.shapeOpacity = 1,
    this.shapeFillColorValue,
    this.shapeFillOpacity = 0.2,
    this.textFontFamily = 'Segoe UI',
    this.textFontSize = 16,
    this.textColorValue = 0xFF0F172A,
    this.textBackgroundColorValue,
    this.textAlignment = TextBoxAlignment.left,
    this.textBold = false,
    this.textItalic = false,
    this.textUnderline = false,
  });

  /// Active shape variant.
  final ShapeKind shapeKind;

  /// Shape border color.
  final int shapeStrokeColorValue;

  /// Shape border width in points.
  final double shapeStrokeWidth;

  /// Shape opacity.
  final double shapeOpacity;

  /// Optional shape fill ARGB color.
  final int? shapeFillColorValue;

  /// Shape interior fill opacity.
  final double shapeFillOpacity;

  /// Text box font family.
  final String textFontFamily;

  /// Text box font size.
  final double textFontSize;

  /// Text box foreground color.
  final int textColorValue;

  /// Optional text box background color.
  final int? textBackgroundColorValue;

  /// Text box horizontal alignment.
  final TextBoxAlignment textAlignment;

  /// Bold toggle.
  final bool textBold;

  /// Italic toggle.
  final bool textItalic;

  /// Underline toggle.
  final bool textUnderline;

  /// Returns a copy with overridden properties.
  ObjectToolSettingsState copyWith({
    ShapeKind? shapeKind,
    int? shapeStrokeColorValue,
    double? shapeStrokeWidth,
    double? shapeOpacity,
    int? shapeFillColorValue,
    bool clearShapeFill = false,
    double? shapeFillOpacity,
    String? textFontFamily,
    double? textFontSize,
    int? textColorValue,
    int? textBackgroundColorValue,
    bool clearTextBackground = false,
    TextBoxAlignment? textAlignment,
    bool? textBold,
    bool? textItalic,
    bool? textUnderline,
  }) {
    return ObjectToolSettingsState(
      shapeKind: shapeKind ?? this.shapeKind,
      shapeStrokeColorValue:
          shapeStrokeColorValue ?? this.shapeStrokeColorValue,
      shapeStrokeWidth: shapeStrokeWidth ?? this.shapeStrokeWidth,
      shapeOpacity: shapeOpacity ?? this.shapeOpacity,
      shapeFillColorValue: clearShapeFill
          ? null
          : (shapeFillColorValue ?? this.shapeFillColorValue),
      shapeFillOpacity: shapeFillOpacity ?? this.shapeFillOpacity,
      textFontFamily: textFontFamily ?? this.textFontFamily,
      textFontSize: textFontSize ?? this.textFontSize,
      textColorValue: textColorValue ?? this.textColorValue,
      textBackgroundColorValue: clearTextBackground
          ? null
          : (textBackgroundColorValue ?? this.textBackgroundColorValue),
      textAlignment: textAlignment ?? this.textAlignment,
      textBold: textBold ?? this.textBold,
      textItalic: textItalic ?? this.textItalic,
      textUnderline: textUnderline ?? this.textUnderline,
    );
  }
}

/// Manages Shapes and Text tool options.
final class ObjectToolSettingsController
    extends Notifier<ObjectToolSettingsState> {
  @override
  ObjectToolSettingsState build() => const ObjectToolSettingsState();

  /// Sets active [ShapeKind].
  void setShapeKind(ShapeKind kind) =>
      state = state.copyWith(shapeKind: kind);

  /// Sets shape stroke color.
  void setShapeStrokeColor(int argb) =>
      state = state.copyWith(shapeStrokeColorValue: argb);

  /// Sets shape stroke width.
  void setShapeStrokeWidth(double width) =>
      state = state.copyWith(shapeStrokeWidth: width.clamp(0.5, 24.0));

  /// Sets or clears shape interior fill color.
  void setShapeFillColor(int? argb) => state = argb == null
      ? state.copyWith(clearShapeFill: true)
      : state.copyWith(shapeFillColorValue: argb);

  /// Sets shape fill opacity.
  void setShapeFillOpacity(double opacity) =>
      state = state.copyWith(shapeFillOpacity: opacity.clamp(0.0, 1.0));

  /// Sets text font size.
  void setTextFontSize(double size) =>
      state = state.copyWith(textFontSize: size.clamp(8.0, 72.0));

  /// Sets text color.
  void setTextColor(int argb) =>
      state = state.copyWith(textColorValue: argb);

  /// Sets text horizontal alignment.
  void setTextAlignment(TextBoxAlignment alignment) =>
      state = state.copyWith(textAlignment: alignment);

  /// Toggles bold.
  void toggleTextBold() => state = state.copyWith(textBold: !state.textBold);

  /// Toggles italic.
  void toggleTextItalic() =>
      state = state.copyWith(textItalic: !state.textItalic);

  /// Toggles underline.
  void toggleTextUnderline() =>
      state = state.copyWith(textUnderline: !state.textUnderline);
}

/// Riverpod provider for [ObjectToolSettingsController].
final objectToolSettingsControllerProvider =
    NotifierProvider<ObjectToolSettingsController, ObjectToolSettingsState>(
  ObjectToolSettingsController.new,
);
