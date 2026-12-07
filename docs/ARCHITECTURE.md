# InkDesk Architecture

## 1. Layered Clean Architecture

```text
UI (Widgets, Toolbars, Panels, Screens)
  └── Application State & Controllers (Riverpod Notifiers)
        └── Domain Models & Commands (InkDocument, InkStroke, AnnotationObject, HistoryStack)
              └── Service & Repository Interfaces (PdfRenderService, DocumentRepository, ExportService, SettingsRepository, FileSystemService, StylusInputAdapter, ProjectStore)
                    └── Platform & Package Implementations (pdfrx, stylet, drift/sqlite3, shared_preferences, dart:io)
```

- **No business logic in widgets**: Widgets observe immutable state via Riverpod providers and invoke controller methods or `HistoryCommand`s.
- **Testable boundaries**: All external services sit behind Dart `abstract interface class` contracts so unit and widget tests inject fakes or `mocktail` mocks without touching disk or native PDFium binaries.

## 2. Coordinate Spaces

1. **Page Coordinates (canonical storage)**: Every `InkPoint`, `TextAnnotation`, `ShapeAnnotation`, and `ImageAnnotation` is persisted in **72-DPI page-local points** relative to the unrotated page origin `(0, 0)`. This keeps strokes pixel-accurate across zoom (`10%–800%`), window resizing, HiDPI scaling, and page rotation (`0°/90°/180°/270°`).
2. **Viewport / Screen Coordinates**: `ViewportController` transforms between screen pixels and page coordinates via an affine zoom + pan matrix.

## 3. Project Format (`.inkdesk` Folder-Based Package)

We choose a **folder-based project format** (`<name>.inkdesk/`) rather than a single monolithic archive for three reasons:
1. **Incremental atomic saves**: Modifying annotations on Page 4 writes `pages/<pageId>.json.tmp` and renames atomically without re-zipping an entire 200 MB PDF or embedded image assets.
2. **Immutable source PDF**: Referenced PDFs stay untouched or copied safely inside the project without re-encoding.
3. **Crash recovery**: Autosave snapshots live cleanly under `.recovery/` alongside `manifest.json` (`schemaVersion: 1`).

```text
MyNotes.inkdesk/
  manifest.json        # schemaVersion, document metadata, ordered page descriptors
  pages/
    <pageId>.json      # vector strokes, text, shapes, image references for that page
  assets/              # copied local PNG/JPG/WebP/GIF assets
  thumbnails/          # cached page previews
  .recovery/           # autosave recovery snapshots
```

## 4. Stylus & Wacom Integration Model

- `StylusInputAdapter` wraps Flutter's `PointerEvent` pipeline by default (`FlutterPointerStylusAdapter`) and allows `stylet` to supplement pressure, tilt, orientation, barrel rotation, and pen-action events when supported.
- If `stylet` is unavailable on a given OS/compositor, InkDesk falls back cleanly to `PointerEvent` without failing startup or mouse/touch drawing.
- **Wacom Pen Buttons**: InkDesk never mutates global OS or Wacom driver settings. Instead, `CommandRegistry` exposes every action as a named `AppCommandId` with customizable, conflict-checked shortcuts that users bind in Wacom Center's application-specific settings.
