import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/app/app.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/ink/models/ink_models.dart';
import 'package:inkdesk/settings/controllers/shortcut_controller.dart';
import 'package:inkdesk/settings/models/app_settings.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:material_ui/material_ui.dart';

final class _FakeSettingsRepo implements SettingsRepository {
  AppSettings _settings = const AppSettings();

  @override
  Future<Result<AppSettings>> loadSettings() async =>
      Success<AppSettings>(_settings);

  @override
  Future<Result<AppSettings>> resetSettings() async {
    _settings = const AppSettings();
    return Success<AppSettings>(_settings);
  }

  @override
  Future<Result<void>> saveSettings(AppSettings settings) async {
    _settings = settings;
    return const Success<void>(null);
  }
}

final class _MemFs implements FileSystemService {
  final Map<String, String> _files = <String, String>{};

  @override
  Future<bool> directoryExists(String path) async => true;

  @override
  Future<Result<void>> ensureDirectory(String path) async =>
      const Success<void>(null);

  @override
  Future<bool> fileExists(String path) async => _files.containsKey(path);

  @override
  Future<Result<String>> getAppSupportDirectory() async =>
      const Success<String>('/mem/support');

  @override
  Future<Result<String>> getCacheDirectory() async =>
      const Success<String>('/mem/cache');

  @override
  Future<Result<String>> getDefaultDocumentsDirectory() async =>
      const Success<String>('/mem/docs');

  @override
  Future<Result<Uint8List>> readBytes(String path) async =>
      const Failure<Uint8List>(
        FileSystemError(message: 'Empty', recoverySuggestion: 'None'),
      );

  @override
  Future<Result<String>> readString(String path) async {
    final v = _files[path];
    if (v == null) {
      return const Failure<String>(
        FileSystemError(message: 'Missing', recoverySuggestion: 'None'),
      );
    }
    return Success<String>(v);
  }

  @override
  Future<Result<void>> writeStringAtomically(
    String path,
    String content,
  ) async {
    _files[path] = content;
    return const Success<void>(null);
  }
}

void main() {
  testWidgets(
      'Command Palette executes tool commands and Settings barrel button updates state',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fs = _MemFs();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          fileSystemServiceProvider.overrideWithValue(fs),
          settingsRepositoryProvider.overrideWithValue(_FakeSettingsRepo()),
          stylusInputAdapterProvider
              .overrideWithValue(const FlutterPointerStylusAdapter()),
        ],
        child: const InkDeskApp(),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(InkDeskApp)),
    );
    await tester.tap(find.text('New Custom Notebook'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Notebook'));
    await tester.pumpAndSettle();

    // Trigger Command Palette via header button.
    await tester.tap(find.byTooltip('Command Palette (Ctrl+K)'));
    await tester.pumpAndSettle();
    expect(find.text('Command Palette'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Type a command (e.g. Export, Eraser, Fit Width)…'),
      'Highlighter',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activate Highlighter'));
    await tester.pumpAndSettle();

    expect(
      container.read(workspaceControllerProvider).activeTool,
      InkToolKind.highlighter,
    );

    // Navigate to Settings -> Pen & Wacom and verify barrel button dropdown + shortcuts card.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pen & Wacom'));
    await tester.pumpAndSettle();
    expect(
      find.text('Direct Stylus Barrel Buttons (Hold Temporary Tool)'),
      findsOneWidget,
    );
    expect(find.text('Keyboard Shortcuts & Wacom Mappings'), findsOneWidget);

    container
        .read(shortcutControllerProvider.notifier)
        .setPrimaryBarrelAction(PenButtonAction.temporaryPan);
    await tester.pumpAndSettle();
    expect(
      container.read(shortcutControllerProvider).primaryBarrelAction,
      PenButtonAction.temporaryPan,
    );
  });

  testWidgets('GoToPageDialog jumps to chosen page', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fs = _MemFs();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          fileSystemServiceProvider.overrideWithValue(fs),
          settingsRepositoryProvider.overrideWithValue(_FakeSettingsRepo()),
          stylusInputAdapterProvider
              .overrideWithValue(const FlutterPointerStylusAdapter()),
        ],
        child: const InkDeskApp(),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(InkDeskApp)),
    );
    await tester.tap(find.text('New Custom Notebook'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Notebook'));
    await tester.pumpAndSettle();

    // Add 2 extra pages.
    container.read(documentControllerProvider.notifier)
      ..insertPage(afterIndex: 0)
      ..insertPage(afterIndex: 1);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Command Palette (Ctrl+K)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(
        TextField,
        'Type a command (e.g. Export, Eraser, Fit Width)…',
      ),
      'Go to Page',
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(ListTile),
        matching: find.text('Go to Page'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Page Number (1–3)'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '3');
    await tester.tap(find.text('Jump'));
    await tester.pumpAndSettle();

    expect(container.read(workspaceControllerProvider).currentPageIndex, 2);
  });
}
