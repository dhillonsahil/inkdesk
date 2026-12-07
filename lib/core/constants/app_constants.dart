/// Application-wide constants for InkDesk.
abstract final class AppConstants {
  /// Display name of the application.
  static const String appName = 'InkDesk';

  /// Current semantic version shown in UI and diagnostics.
  static const String appVersion = '0.1.0';

  /// Current `.inkdesk` project format schema version.
  static const int projectSchemaVersion = 1;

  /// Primary project directory/archive extension.
  static const String projectExtension = '.inkdesk';

  /// Default minimum canvas zoom factor (10%).
  static const double minZoom = 0.10;

  /// Default maximum canvas zoom factor (800%).
  static const double maxZoom = 8;

  /// Default canvas zoom factor (100%).
  static const double defaultZoom = 1;

  /// Standard A4 portrait width in logical PDF points (72 DPI).
  static const double a4WidthPt = 595.28;

  /// Standard A4 portrait height in logical PDF points (72 DPI).
  static const double a4HeightPt = 841.89;

  /// Standard US Letter width in logical PDF points (72 DPI).
  static const double letterWidthPt = 612;

  /// Standard US Letter height in logical PDF points (72 DPI).
  static const double letterHeightPt = 792;

  /// Default maximum undo/redo history entries per open document.
  static const int maxHistoryEntries = 150;

  /// Default autosave interval in seconds.
  static const int defaultAutosaveIntervalSeconds = 30;

  /// Width of the left vertical tool rail in logical pixels.
  static const double toolRailWidth = 56;

  /// Default width of the collapsible document sidebar in logical pixels.
  static const double documentSidebarWidth = 248;

  /// Default width of the collapsible properties inspector in logical pixels.
  static const double propertiesPanelWidth = 264;

  /// Height of the bottom workspace status bar in logical pixels.
  static const double statusBarHeight = 28;

  /// Height of the integrated desktop header bar in logical pixels.
  static const double headerBarHeight = 46;
}
