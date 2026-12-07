import 'dart:io';

import 'package:flutter/foundation.dart';

/// Describes desktop platform capabilities, keyboard modifier conventions, and
/// stylus input notes without hardcoding user-specific paths.
final class DesktopPlatformInfo {
  /// Creates [DesktopPlatformInfo].
  const DesktopPlatformInfo({
    required this.platformName,
    required this.isMacOs,
    required this.isWindows,
    required this.isLinux,
    required this.primaryModifierLabel,
    required this.stylusStackSummary,
  });

  /// Detects current runtime platform safely (including under widget tests).
  factory DesktopPlatformInfo.detect() {
    if (kIsWeb) {
      return const DesktopPlatformInfo(
        platformName: 'Web (Unsupported Target)',
        isMacOs: false,
        isWindows: false,
        isLinux: false,
        primaryModifierLabel: 'Ctrl',
        stylusStackSummary: 'Standard browser PointerEvent',
      );
    }
    if (Platform.isWindows) {
      return const DesktopPlatformInfo(
        platformName: 'Windows',
        isMacOs: false,
        isWindows: true,
        isLinux: false,
        primaryModifierLabel: 'Ctrl',
        stylusStackSummary:
            'Windows Ink / PointerEvent pipeline + optional stylet telemetry; '
            'Wacom Center app-specific key bindings recommended for pen side buttons.',
      );
    }
    if (Platform.isMacOS) {
      return const DesktopPlatformInfo(
        platformName: 'macOS',
        isMacOs: true,
        isWindows: false,
        isLinux: false,
        primaryModifierLabel: 'Cmd',
        stylusStackSummary:
            'macOS AppKit NSEvent tablet/stylus pipeline + optional stylet telemetry; '
            'Wacom Center app-specific key bindings recommended for pen side buttons.',
      );
    }
    if (Platform.isLinux) {
      return const DesktopPlatformInfo(
        platformName: 'Linux (X11/Wayland)',
        isMacOs: false,
        isWindows: false,
        isLinux: true,
        primaryModifierLabel: 'Ctrl',
        stylusStackSummary:
            'GTK3 / X11 & Wayland pointer pipeline + optional stylet telemetry; '
            'Wayland tablet button exposure varies by compositor.',
      );
    }
    return DesktopPlatformInfo(
      platformName: Platform.operatingSystem,
      isMacOs: false,
      isWindows: false,
      isLinux: false,
      primaryModifierLabel: 'Ctrl',
      stylusStackSummary: 'Standard Flutter PointerEvent pipeline.',
    );
  }

  /// Display OS name.
  final String platformName;

  /// True on macOS.
  final bool isMacOs;

  /// True on Windows.
  final bool isWindows;

  /// True on Linux.
  final bool isLinux;

  /// Primary shortcut modifier (`Cmd` on macOS, `Ctrl` on Windows/Linux).
  final String primaryModifierLabel;

  /// Human-readable summary of stylus & Wacom support on the current OS.
  final String stylusStackSummary;
}
