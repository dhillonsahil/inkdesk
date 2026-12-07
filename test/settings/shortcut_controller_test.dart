import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/settings/controllers/shortcut_controller.dart';
import 'package:inkdesk/settings/shortcut_registry.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:path/path.dart' as p;

final class _MemFs implements FileSystemService {
  final Map<String, String> files = <String, String>{};

  @override
  Future<bool> directoryExists(String path) async => true;

  @override
  Future<Result<void>> ensureDirectory(String path) async =>
      const Success<void>(null);

  @override
  Future<bool> fileExists(String path) async => files.containsKey(path);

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
        FileSystemError(
          message: 'Not found',
          recoverySuggestion: 'None',
        ),
      );

  @override
  Future<Result<String>> readString(String path) async {
    final value = files[path];
    if (value == null) {
      return const Failure<String>(
        FileSystemError(
          message: 'Not found',
          recoverySuggestion: 'None',
        ),
      );
    }
    return Success<String>(value);
  }

  @override
  Future<Result<void>> writeStringAtomically(
    String path,
    String content,
  ) async {
    files[path] = content;
    return const Success<void>(null);
  }
}

void main() {
  test('ShortcutController persists and reloads custom profile JSON', () async {
    final fs = _MemFs();
    final container1 = ProviderContainer(
      overrides: [fileSystemServiceProvider.overrideWithValue(fs)],
    );
    addTearDown(container1.dispose);

    final notifier = container1.read(shortcutControllerProvider.notifier);
    final customPen = ShortcutBinding(
      keyId: LogicalKeyboardKey.keyQ.keyId,
      primaryModifier: true,
    );
    await notifier.setShortcut(AppCommandId.activatePen, customPen);

    final savedPath = p.join('/mem/support', 'shortcut_profile.json');
    expect(fs.files.containsKey(savedPath), isTrue);

    final decoded = jsonDecode(fs.files[savedPath]!) as Map<String, Object?>;
    expect(decoded.containsKey('bindings'), isTrue);

    final container2 = ProviderContainer(
      overrides: [fileSystemServiceProvider.overrideWithValue(fs)],
    );
    addTearDown(container2.dispose);
    container2.read(shortcutControllerProvider);
    await Future<void>.delayed(Duration.zero);

    final reloaded = container2.read(shortcutControllerProvider);
    expect(reloaded.bindings[AppCommandId.activatePen], customPen);
  });

  test('conflict detection, reset, import validation, and barrel actions work',
      () async {
    final fs = _MemFs();
    final container = ProviderContainer(
      overrides: [fileSystemServiceProvider.overrideWithValue(fs)],
    );
    addTearDown(container.dispose);

    final notifier = container.read(shortcutControllerProvider.notifier);
    final initial = container.read(shortcutControllerProvider);

    final eraserBinding = initial.bindings[AppCommandId.activateEraser]!;
    final conflicts = notifier.previewConflicts(
      eraserBinding,
      forCommand: AppCommandId.activatePen,
    );
    expect(conflicts, contains(AppCommandId.activateEraser));

    notifier
      ..setPrimaryBarrelAction(PenButtonAction.temporaryPan)
      ..setSecondaryBarrelAction(PenButtonAction.none);
    final updated = container.read(shortcutControllerProvider);
    expect(updated.primaryBarrelAction, PenButtonAction.temporaryPan);
    expect(updated.secondaryBarrelAction, PenButtonAction.none);

    final invalidImport = await notifier.importProfileJson('{invalid json');
    expect(invalidImport.isFailure, isTrue);

    await notifier.resetToDefaults();
    final reset = container.read(shortcutControllerProvider);
    expect(
      reset.bindings[AppCommandId.activatePen],
      ShortcutBinding(keyId: LogicalKeyboardKey.keyP.keyId),
    );
  });
}
