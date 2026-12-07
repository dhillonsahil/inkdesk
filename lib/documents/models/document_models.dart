import 'package:flutter/foundation.dart';
import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/core/constants/app_constants.dart';

/// Top-level document kind supported by InkDesk.
enum DocumentKind {
  /// Immutable source PDF paired with an editable annotation overlay.
  pdfNotebook,

  /// Native multi-page notebook with configurable templates and backgrounds.
  customNotebook,
}

/// Persistence lifecycle state displayed in the workspace header and status bar.
enum SaveState {
  /// All edits are persisted cleanly on disk.
  saved,

  /// Document contains in-memory modifications not yet written to disk.
  unsavedChanges,

  /// Asynchronous save/atomic write is currently in progress.
  saving,

  /// Last save attempt failed; user should inspect error banner.
  error,
}

/// Supported custom page templates.
enum PageTemplateKind {
  /// Unlined blank page.
  blank,

  /// Narrow-spaced horizontal ruled lines.
  ruledNarrow,

  /// Medium-spaced horizontal ruled lines.
  ruledMedium,

  /// Wide-spaced horizontal ruled lines.
  ruledWide,

  /// Square engineering/math grid.
  graph,

  /// Minimal dot-grid pattern.
  dotGrid,

  /// Cornell note-taking layout.
  cornell,

  /// User-defined custom template.
  custom,
}

/// Clockwise page rotation steps.
enum PageRotation {
  /// 0 degrees (upright).
  deg0(0),

  /// 90 degrees clockwise.
  deg90(90),

  /// 180 degrees.
  deg180(180),

  /// 270 degrees clockwise.
  deg270(270);

  const PageRotation(this.degrees);

  /// Numeric rotation angle in degrees.
  final int degrees;
}

/// Preset page background colors (plus custom ARGB).
enum PageBackgroundPreset {
  /// Pure paper white (`#FFFFFF`).
  white(0xFFFFFFFF, 'White'),

  /// Warm off-white / cream (`#FAF6EE`).
  offWhiteCream(0xFFFAF6EE, 'Cream'),

  /// Soft light gray (`#F1F5F9`).
  lightGray(0xFFF1F5F9, 'Light Gray'),

  /// Charcoal dark gray (`#1E293B`).
  darkGray(0xFF1E293B, 'Dark Gray'),

  /// Deep black (`#0B0F19`).
  black(0xFF0B0F19, 'Black'),

  /// Custom user-specified ARGB color.
  custom(0xFFFFFFFF, 'Custom');

  const PageBackgroundPreset(this.defaultArgb, this.label);

  /// Default ARGB color integer for this preset.
  final int defaultArgb;

  /// Human-readable label.
  final String label;
}

/// Page margins in logical points (72 DPI).
final class PageMargin {
  /// Creates [PageMargin].
  const PageMargin({
    this.left = 48.0,
    this.top = 56.0,
    this.right = 48.0,
    this.bottom = 48.0,
  });

  /// Left margin in points.
  final double left;

  /// Top margin in points.
  final double top;

  /// Right margin in points.
  final double right;

  /// Bottom margin in points.
  final double bottom;
}

/// Immutable model of a single page inside a PDF or Custom Notebook.
final class NotebookPage {
  /// Creates a [NotebookPage].
  const NotebookPage({
    required this.id,
    required this.index,
    this.width = AppConstants.a4WidthPt,
    this.height = AppConstants.a4HeightPt,
    this.rotation = PageRotation.deg0,
    this.backgroundPreset = PageBackgroundPreset.white,
    this.backgroundColorValue = 0xFFFFFFFF,
    this.template = PageTemplateKind.blank,
    this.rulingSpacing = 24.0,
    this.margin = const PageMargin(),
    this.annotations = const <AnnotationObject>[],
    this.notes,
    this.tags = const <String>[],
  });

  /// Stable unique page identifier.
  final String id;

  /// Zero-based page index inside the document.
  final int index;

  /// Page width in 72-DPI logical points.
  final double width;

  /// Page height in 72-DPI logical points.
  final double height;

  /// Clockwise rotation applied to the page.
  final PageRotation rotation;

  /// Selected background preset.
  final PageBackgroundPreset backgroundPreset;

  /// Resolved ARGB background color.
  final int backgroundColorValue;

  /// Background ruling/grid template (used by custom notebooks).
  final PageTemplateKind template;

  /// Grid or ruling line spacing in logical points.
  final double rulingSpacing;

  /// Page margins.
  final PageMargin margin;

  /// Vector and media annotations belonging to this page.
  final List<AnnotationObject> annotations;

  /// Optional plain-text notes attached to the page.
  final String? notes;

  /// Optional page tags for filtering/bookmarks.
  final List<String> tags;

  /// Returns a copy with overridden properties.
  NotebookPage copyWith({
    String? id,
    int? index,
    double? width,
    double? height,
    PageRotation? rotation,
    PageBackgroundPreset? backgroundPreset,
    int? backgroundColorValue,
    PageTemplateKind? template,
    double? rulingSpacing,
    PageMargin? margin,
    List<AnnotationObject>? annotations,
    String? notes,
    List<String>? tags,
  }) {
    return NotebookPage(
      id: id ?? this.id,
      index: index ?? this.index,
      width: width ?? this.width,
      height: height ?? this.height,
      rotation: rotation ?? this.rotation,
      backgroundPreset: backgroundPreset ?? this.backgroundPreset,
      backgroundColorValue: backgroundColorValue ?? this.backgroundColorValue,
      template: template ?? this.template,
      rulingSpacing: rulingSpacing ?? this.rulingSpacing,
      margin: margin ?? this.margin,
      annotations: annotations ?? this.annotations,
      notes: notes ?? this.notes,
      tags: tags ?? this.tags,
    );
  }
}

/// Immutable page bookmark entry persisted inside an [InkDocument] manifest.
@immutable
final class DocumentBookmark {
  /// Creates a [DocumentBookmark].
  const DocumentBookmark({
    required this.id,
    required this.pageIndex,
    required this.label,
    required this.createdAt,
  });

  /// Unique bookmark identifier.
  final String id;

  /// Zero-based bookmarked page index.
  final int pageIndex;

  /// User-facing bookmark label.
  final String label;

  /// UTC creation timestamp.
  final DateTime createdAt;

  /// Returns a copy with overridden properties.
  DocumentBookmark copyWith({
    String? id,
    int? pageIndex,
    String? label,
    DateTime? createdAt,
  }) {
    return DocumentBookmark(
      id: id ?? this.id,
      pageIndex: pageIndex ?? this.pageIndex,
      label: label ?? this.label,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

/// Top-level immutable document aggregate representing an open PDF or Custom Notebook.
final class InkDocument {
  /// Creates an [InkDocument].
  const InkDocument({
    required this.id,
    required this.title,
    required this.kind,
    required this.pages,
    required this.createdAt,
    required this.updatedAt,
    this.sourcePdfPath,
    this.projectPath,
    this.schemaVersion = AppConstants.projectSchemaVersion,
    this.saveState = SaveState.saved,
    this.isInfiniteCanvas = false,
    this.bookmarks = const <DocumentBookmark>[],
  });

  /// Unique document identifier.
  final String id;

  /// User-facing document title.
  final String title;

  /// Whether this is a PDF Notebook or Custom Notebook.
  final DocumentKind kind;

  /// Path to the immutable source PDF (null for custom notebooks).
  final String? sourcePdfPath;

  /// Path to the `.inkdesk` local project directory (null until saved).
  final String? projectPath;

  /// Ordered list of pages.
  final List<NotebookPage> pages;

  /// UTC creation timestamp.
  final DateTime createdAt;

  /// UTC last-modified timestamp.
  final DateTime updatedAt;

  /// Project schema version for forward-compatible migrations.
  final int schemaVersion;

  /// Current persistence status.
  final SaveState saveState;

  /// Optional infinite whiteboard mode flag.
  final bool isInfiniteCanvas;

  /// Page bookmarks persisted in the document manifest.
  final List<DocumentBookmark> bookmarks;

  /// Total number of pages in this document.
  int get pageCount => pages.length;

  /// Returns true if [pageIndex] has a bookmark.
  bool isPageBookmarked(int pageIndex) =>
      bookmarks.any((b) => b.pageIndex == pageIndex);

  /// Returns a copy with overridden properties.
  InkDocument copyWith({
    String? id,
    String? title,
    DocumentKind? kind,
    String? sourcePdfPath,
    String? projectPath,
    List<NotebookPage>? pages,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? schemaVersion,
    SaveState? saveState,
    bool? isInfiniteCanvas,
    List<DocumentBookmark>? bookmarks,
  }) {
    return InkDocument(
      id: id ?? this.id,
      title: title ?? this.title,
      kind: kind ?? this.kind,
      sourcePdfPath: sourcePdfPath ?? this.sourcePdfPath,
      projectPath: projectPath ?? this.projectPath,
      pages: pages ?? this.pages,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      saveState: saveState ?? this.saveState,
      isInfiniteCanvas: isInfiniteCanvas ?? this.isInfiniteCanvas,
      bookmarks: bookmarks ?? this.bookmarks,
    );
  }
}

/// Summary entry shown in the Home / Recents list.
final class RecentDocumentEntry {
  /// Creates a [RecentDocumentEntry].
  const RecentDocumentEntry({
    required this.id,
    required this.title,
    required this.kind,
    required this.path,
    required this.lastOpenedAt,
    this.pageCount = 1,
    this.thumbnailPath,
  });

  /// Document identifier.
  final String id;

  /// Document title.
  final String title;

  /// Document kind.
  final DocumentKind kind;

  /// Local path to the `.inkdesk` project or source PDF.
  final String path;

  /// Last opened UTC timestamp.
  final DateTime lastOpenedAt;

  /// Number of pages.
  final int pageCount;

  /// Optional cached thumbnail image path.
  final String? thumbnailPath;
}
