import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/settings/shortcut_registry.dart';

void main() {
  group('CommandRegistry', () {
    test('registers default bindings for every AppCommandId', () {
      final registry = CommandRegistry();
      for (final command in AppCommandId.values) {
        expect(
          registry.bindingFor(command),
          isNotNull,
          reason: 'Missing default shortcut for ${command.id}',
        );
      }
    });

    test('detects shortcut conflicts and formats platform labels', () {
      final registry = CommandRegistry();
      final penBinding = registry.bindingFor(AppCommandId.activatePen)!;

      final conflicts = registry.setBinding(
        AppCommandId.activateHighlighter,
        penBinding,
      );

      expect(conflicts, contains(AppCommandId.activatePen));
      expect(
        ShortcutBinding(
          keyId: LogicalKeyboardKey.keyS.keyId,
          primaryModifier: true,
        ).formatLabel(isMacOs: false),
        'Ctrl+S',
      );
      expect(
        ShortcutBinding(
          keyId: LogicalKeyboardKey.keyS.keyId,
          primaryModifier: true,
        ).formatLabel(isMacOs: true),
        'Cmd+S',
      );
    });

    test('exports and imports shortcut profiles and resets to defaults', () {
      final original = CommandRegistry();
      final customBinding = ShortcutBinding(
        keyId: LogicalKeyboardKey.keyK.keyId,
        primaryModifier: true,
        alt: true,
      );
      original.setBinding(AppCommandId.activateEraser, customBinding);

      final json = original.exportProfileJson();
      final restored = CommandRegistry()..importProfileJson(json);

      expect(restored.bindingFor(AppCommandId.activateEraser), customBinding);

      restored.resetToDefaults();
      expect(
        restored.bindingFor(AppCommandId.activateEraser),
        ShortcutBinding(keyId: LogicalKeyboardKey.keyE.keyId),
      );
    });
  });
}
