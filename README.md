# InkDesk

InkDesk is a local-first, cross-platform Flutter desktop application for **PDF annotation** and **handwritten digital notebooks**, built for **Windows**, **macOS**, and **Linux** and optimized for **Wacom tablets, Wacom One displays, and styluses**.

## Key Principles

- **Local-First & Private**: Zero telemetry, no account required, no cloud lock-in.
- **Immutable Source PDFs**: Original PDFs are never modified unless explicitly requested; vector annotations are stored separately in `.inkdesk` project folders and flattened only during export.
- **Low-Latency Stylus Input**: Decouples Flutter's `PointerEvent` pipeline and optional `stylet` telemetry behind `StylusInputAdapter`, with active-stroke overlays and dirty-region painting (Milestone 3).
- **Clean Architecture**: UI widgets are decoupled from domain models, controllers (Riverpod), repositories, and platform adapters.

## Prerequisites

- **Flutter SDK**: 3.50+ (Dart 3.14+) with desktop support enabled.
- **Windows**: Visual Studio 2022 ("Desktop development with C++") and **Windows Developer Mode** enabled (required for plugin symlink support).
- **macOS**: Xcode 15+ targeting macOS 12.0+ (required by `pdfrx` / PDFium XCFrameworks).
- **Linux**: `clang`, `cmake`, `ninja-build`, `pkg-config`, `libgtk-3-dev` (X11 and Wayland).

## Getting Started

```bash
flutter pub get
flutter analyze
flutter test
```

Run on desktop:

```bash
flutter run -d windows
flutter run -d macos
flutter run -d linux
```

## Documentation

- [Architecture Overview](docs/ARCHITECTURE.md)
- [Packaging & Release Builds (Windows, macOS, Linux)](docs/PACKAGING.md)
- [Changelog](CHANGELOG.md)
- [License](LICENSE)
