# Changelog

All notable changes to InkDesk will be documented in this file.

## [0.9.0] - Milestone 9: Bookmarks, Search, PDF Outline, Text Copy & Custom Templates

- Implemented persistent page bookmarks (`DocumentBookmark` in `InkDocument` and `JsonAnnotationCodec`), header bookmark toggle, and sidebar **Bookmarks** tab.
- Implemented `PdfDocumentInspector` on `PdfrxRenderService` (`loadOutline` & `extractPageText`) plus offline `DocumentSearchService` scanning PDF text, `TextAnnotation`s, and `NotebookPage.notes`.
- Upgraded `DocumentSidebar` into a 4-tab local navigator (`Pages`, `Bookmarks`, `Outline`, `Search`) with embedded **Extract / Copy Page Text** modal viewer.
- Implemented `CustomTemplateController` (`custom_templates.json`) and **Save as Custom Template** / reusable template chips in `PropertiesPanel`.
- Added unit and widget tests for bookmark serialization, multi-source document search, PDF outline navigation, and custom template persistence.

## [0.8.0] - Milestone 8: Persistence, Recovery, Onboarding & Diagnostics

- Implemented `AutosaveRecoveryService` storing debounced `.recovery/` snapshots for unsaved changes and exposing Home-screen session recovery / discard banners.
- Added `manifest.json.bak` atomic backup creation and automatic corrupt-manifest recovery in `LocalProjectStore`, plus `ManifestMigrator` schema validation/migration.
- Implemented `SqliteMetadataStore` (`LocalMetadataStore`) using local SQLite (`sqlite3`) with automatic `FileSystemService` JSON fallback for headless/test environments.
- Added `WacomOnboardingDialog` 3-step guided setup (local-first privacy, live stylus test pad, Wacom Center profile guide).
- Upgraded `WorkspaceDiagnosticsHud` with live rolling FPS / frame timings and `PdfrxRenderService` PDFium cache MiB telemetry.
- Added cross-platform desktop packaging & build documentation (`docs/PACKAGING.md`) and unit/widget tests for autosave recovery, `.bak` fallback, migrations, SQLite/JSON recents, and onboarding.

## [0.7.0] - Milestone 7: Shortcuts, Command Palette & Wacom Pen Actions

- Implemented `ShortcutController` persisting customizable keyboard shortcut bindings in `shortcut_profile.json` and stylus barrel button overrides.
- Added dynamic `CallbackShortcuts` execution in `WorkspaceShell` + shared `executeWorkspaceCommand` dispatcher covering all `AppCommandId` actions (`Tools`, `Edit`, `View`, `Navigation`, `File`, `Workspace`, `Input`).
- Added `CommandPaletteDialog` (`Ctrl/Cmd+K` and header bar button) and `GoToPageDialog` for instant keyboard-first navigation.
- Added `ShortcutCaptureDialog`, conflict detection preview, JSON profile import/export, and Wacom Pen Barrel Button Mappings in `SettingsScreen`.
- Wired temporary stylus barrel button actions (`Hold for Temporary Eraser` and `Hold for Temporary Pan`) into `InteractiveCanvasViewport`.
- Added unit and widget tests for shortcut persistence, conflict detection, Command Palette execution, and Wacom barrel button configuration.

## [0.6.0] - Milestone 6: Text, Shapes, and Images

- Implemented `ObjectAnnotationRenderer` and `PageImageLayer` + `StagedImageAssets` for rendering `TextAnnotation` (bold, italic, underline, font size, alignment, background), `ShapeAnnotation` (rectangle, ellipse, line, arrow, polygon, freeform), and local `ImageAnnotation`s (PNG, JPG, WebP, GIF).
- Added `ObjectToolSettingsController`, `TextBoxEditorDialog`, drag-preview shape creation, and local image insertion (`FilePickerService.pickImageFile`) persisted into `.inkdesk/assets/`.
- Extended `InkDeskExportService` to export text, shapes, and embedded images into flattened PDFs and PNG images.
- Added unit and widget tests for mixed object serialization, transforms, PDF export, and creation/undo flows.

## [0.5.0] - Milestone 5: Selection and Editing

- Implemented `AnnotationTransformMath` and `SelectionController` supporting rectangular marquee and freehand lasso selection, move (with optional grid/edge snap), 8-handle resize, rotation, recolor, opacity/thickness changes, z-order (`Bring to Front` / `Send to Back`), group/ungroup, duplicate, copy/cut/paste, select all, and delete.
- Implemented `SelectionOverlayPainter` rendering crisp zoom-independent bounding boxes, handles, and marquee/lasso overlays.
- Implemented `ReplacePageAnnotationsCommand` and `InsertAnnotationsCommand` so all selection edits integrate with the document undo/redo `HistoryStack`.
- Added right-click desktop context menu on the canvas, selection controls in `InkOptionsRibbon` and `PropertiesPanel`, and keyboard shortcuts (`Ctrl/Cmd+C/X/V/D/A`, `Delete`, `Backspace`, `Escape`).
- Added unit and widget tests for selection transforms, lasso hit-testing, and end-to-end selection editing flows.

## [0.4.0] - Milestone 4: PDF Annotation & Export

- Implemented `PdfrxRenderService` (`PdfRenderService`) using PDFium worker isolates, `LruPdfPageCache` (128 MiB default memory cap), resolution clamping, cancellation tokens, and defensive handling for missing, encrypted, and corrupt PDFs.
- Implemented `PdfPageBackgroundWidget` rendering zoom-bucketed PDF pages asynchronously underneath the vector ink overlay in `PdfNotebookScreen`.
- Implemented `LocalDocumentRepository.openPdfDocument` and `DocumentController.openPdfFile` with password prompt unlocking and `.inkdesk` project persistence referencing immutable source PDFs.
- Implemented `InkDeskExportService` (`ExportService`) + `ExportDialog` supporting flattened PDF and per-page PNG export with DPI selection, page range, progress reporting, cancellation, and overwrite-original protection.
- Added unit and widget tests for LRU cache eviction, PDF/PNG export, cancellation, overwrite protection, encrypted PDF unlocking, and PDF annotation saving.

## [0.3.1] - Milestone 3 Desktop UX & Accessibility Fixes

- Added always-visible `InkOptionsRibbon` bar (MS Office / Scrble Ink style) displaying ink color swatches, custom color dialog, stroke thickness dots/slider, presets, straight-line toggle, eraser mode/size, and quick input policy switcher (`Pen Only` by default).
- Replaced `+` crosshair cursor over drawing pages with a live vector pencil/highlighter nib cursor (`ActiveStrokeOverlayPainter._paintPencilCursor`) and eraser reticle.
- Added floating **Exit Fullscreen (Esc)** / **Show Toolbar** controls plus `F11` and `Escape` fullscreen shortcuts, and guarded single-letter tool shortcuts while typing in text inputs.
- Fixed Settings navigation to use `context.push` / `context.pop` so pressing Back returns directly to the open notebook/PDF without losing state, and added a **Resume** banner on `HomeScreen` when a document is open.
- Reduced Windows `ui::AXTree` accessibility tree churn by removing nested `Semantics`/`Tooltip` wrappers, removing dynamic `ValueKey` on the template dropdown, and wrapping decorative custom-paint canvases in `ExcludeSemantics`.

## [0.3.0] - Milestone 3: Ink Engine

- Implemented `StyletStylusInputAdapter` integrating `stylet` telemetry with automatic fallback to `FlutterPointerStylusAdapter`.
- Implemented `InputPolicyFilter` supporting `penOnly`, `penAndMouse`, `penMouseAndTouch`, `touchDrawingEnabled`, `touchPanZoomOnly`, and active-stylus + cooldown palm rejection.
- Implemented `PressureCurve` (`fixedWidth`, `pressureWidth`, `pressureOpacity`, `pressureWidthAndOpacity` with gamma curve and non-stylus fallback), `InkGeometry`, and `InkSmoother` (distance decimation + Centripetal Catmull-Rom interpolation preserving `rawPoints`).
- Implemented separated `CompletedAnnotationsPainter` and dirty-region clipped `ActiveStrokeOverlayPainter` backed by `ActiveStrokeBuffer` (`ChangeNotifier`) and variable-width tapered ribbon rendering (`InkStrokeRenderer`).
- Implemented `InkToolSettingsController` (pen presets, color swatches, recent colors, thickness, opacity, pressure curve, smoothing, straight-line mode; highlighter swatches/opacity; stroke & area eraser), `AddStrokeCommand` / `RemoveAnnotationsCommand`, `InkDrawingSession`, `InputDiagnosticsNotifier`, and workspace keyboard shortcuts (`Ctrl/Cmd+Z`, `Ctrl/Cmd+Shift+Z`, `P`, `H`, `E`, `S`).
- Added unit and widget tests covering smoothing, geometry, pressure curves, palm rejection, `stylet` fallback, undo/redo ink commands, and end-to-end drawing/erasing flows.

## [0.2.0] - Milestone 2: Canvas and Custom Notebooks

- Added `CanvasViewportMath` and `ViewportController` supporting smooth pan (drag, scroll, trackpad), cursor-centered zoom (`10%–800%`), fit-to-width, fit-to-page, actual size, continuous vertical scroll, single-page mode, and page rotations (`0°/90°/180°/270°`).
- Implemented `InteractiveCanvasViewport` and `PageTemplatePainter` supporting blank, narrow/medium/wide ruled, graph grid, dot grid, and Cornell templates with contrast-aware rulings across light and dark paper presets.
- Implemented `DocumentController` with undo/redo-backed page insertion, duplication, deletion, drag-to-reorder, rotation, and per-page template/color updates.
- Implemented live thumbnail previews and page actions in `DocumentSidebar` and `PropertiesPanel`.
- Implemented `JsonAnnotationCodec`, `LocalProjectStore` (atomic `.inkdesk` folder writes), `LocalDocumentRepository` (recents persistence), and `FilePickerService` + `NewNotebookDialog`.
- Added unit tests for viewport math, document controller page CRUD, and project store round-trips, plus widget tests for custom notebook workflows.

## [0.1.0] - Milestone 1: Project Foundation

- Scaffolded Flutter desktop application targeting Windows, macOS (12.0+), and Linux.
- Configured strict static analysis (`very_good_analysis`) and Riverpod + GoRouter foundation.
- Defined core domain models (`InkDocument`, `NotebookPage`, `InkStroke`, `AnnotationObject`, `AppSettings`, `AppError`, `Result`).
- Defined service interfaces (`PdfRenderService`, `ExportService`, `DocumentRepository`, `ProjectStore`, `FileSystemService`, `SettingsRepository`, `StylusInputAdapter`).
- Implemented `HistoryStack` bounded command undo/redo engine and `CommandRegistry` with conflict detection and JSON profile import/export.
- Built the InkDesk desktop workspace shell (header bar, tool rail, collapsible document sidebar, properties inspector, status bar) and placeholder screens for Home/Recents, PDF Notebook, Custom Notebook, and Settings.
- Added unit tests and widget tests covering history, command registry, domain models, stylus adapter, and workspace navigation.
