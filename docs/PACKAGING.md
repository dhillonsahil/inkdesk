# Packaging & Distribution Guide (InkDesk Desktop)

InkDesk is a local-first Flutter desktop application supporting Windows, macOS, and Linux.
All native builds bundle PDFium (via `pdfrx`) and SQLite (via `sqlite3_flutter_libs`).

## 1. Windows (x64 & ARM64)

### Prerequisites
- Windows 10/11 SDK & Visual Studio 2022 ("Desktop development with C++")
- Flutter Windows toolchain enabled (`flutter config --enable-windows-desktop`)
- Windows Developer Mode enabled (for Flutter plugin symlink creation)

### Release Build
```powershell
flutter pub get
flutter test
flutter build windows --release
```
Output bundle directory: `build\windows\x64\runner\Release\` (contains `lumen_board.exe`, `flutter_windows.dll`, `pdfium.dll`, `sqlite3.dll`, and `data\`).

### Installer Packaging (MSIX / Inno Setup)
- **Inno Setup**: Package the full contents of `build\windows\x64\runner\Release\` preserving `data\` and DLLs side-by-side with the executable.
- **MSIX**: Add `msix` configuration or run Windows SDK `makeappx.exe` over the staged Release folder. Sign with your code-signing certificate (`signtool.exe`) before distribution.
- **ARM64**: On Windows ARM64 toolchains, run `flutter build windows --release --target-platform=windows-arm64` if targeting native ARM64 devices.

---

## 2. macOS 12+ (Universal Intel & Apple Silicon)

### Prerequisites
- macOS 12+ with Xcode and CocoaPods installed (`flutter config --enable-macos-desktop`)

### Release Build
```bash
flutter pub get
flutter test
flutter build macos --release
```
Output app bundle: `build/macos/Build/Products/Release/InkDesk.app` (Universal binary containing `arm64` and `x86_64`).

### Sandboxing, Permissions & Notarization
- User-selected read/write access (`com.apple.security.files.user-selected.read-write`) is required for opening local PDFs and saving `.inkdesk` folders via `file_picker`.
- Local `.inkdesk` autosave snapshots and SQLite metadata live under `~/Library/Application Support/InkDesk/`.
- Code-sign with Developer ID (`codesign --deep --force --options runtime`) and notarize via `xcrun notarytool` before creating a `.dmg` (`hdiutil create`).

---

## 3. Linux (X11 & Wayland)

### Prerequisites
- Clang, CMake, Ninja, `pkg-config`, GTK 3 development headers (`libgtk-3-dev`, `libblkid-dev`, `liblzma-dev`)
- `flutter config --enable-linux-desktop`

### Release Build
```bash
flutter pub get
flutter test
flutter build linux --release
```
Output bundle directory: `build/linux/x64/release/bundle/`.

### Stylus / Wacom Tablet Notes (Linux)
- X11 (`GDK_BACKEND=x11`): Wacom `xf86-input-wacom` and `libinput` tablets report pressure, tilt, and eraser tips through GTK pointer events.
- Wayland: GTK 3.24+ forwards `zwp_tablet_tool_v2` pressure/tilt events into Flutter pointer telemetry.
- Package `build/linux/x64/release/bundle/` as an AppImage (`appimagetool`) or `.tar.gz` archive keeping `lib/libpdfium.so` and `lib/libsqlite3.so` intact.
