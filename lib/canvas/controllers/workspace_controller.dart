import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/ink/models/ink_models.dart';

/// Immutable workspace UI and shell state shared across the header, tool rail,
/// sidebar, canvas, properties panel, and status bar.
final class WorkspaceState {
  /// Creates [WorkspaceState].
  const WorkspaceState({
    this.activeTool = InkToolKind.pen,
    this.documentTitle = 'Untitled Notebook',
    this.documentKind = DocumentKind.customNotebook,
    this.currentPageIndex = 0,
    this.totalPages = 1,
    this.zoom = AppConstants.defaultZoom,
    this.saveState = SaveState.saved,
    this.isSidebarOpen = true,
    this.isPropertiesOpen = false,
    this.isToolbarVisible = true,
    this.isFullscreen = false,
    this.canUndo = false,
    this.canRedo = false,
    this.lastInputDevice = PointerKind.unknown,
    this.activeError,
  });

  /// Currently selected tool in the vertical tool rail.
  final InkToolKind activeTool;

  /// Active document display title.
  final String documentTitle;

  /// Active document kind.
  final DocumentKind documentKind;

  /// Zero-based active page index.
  final int currentPageIndex;

  /// Total pages in the active document.
  final int totalPages;

  /// Current viewport zoom factor (`0.10` to `8.00`).
  final double zoom;

  /// Persistence indicator displayed in the status bar and header.
  final SaveState saveState;

  /// Whether the left document/page sidebar is expanded.
  final bool isSidebarOpen;

  /// Whether the right contextual properties inspector is expanded.
  final bool isPropertiesOpen;

  /// Whether the tool rail is visible.
  final bool isToolbarVisible;

  /// Whether distraction-free fullscreen mode is active.
  final bool isFullscreen;

  /// Whether undo is currently available.
  final bool canUndo;

  /// Whether redo is currently available.
  final bool canRedo;

  /// Most recently detected pointer device kind for status indicator.
  final PointerKind lastInputDevice;

  /// Non-fatal recoverable error shown in the status bar / banner.
  final AppError? activeError;

  /// Zoom formatted as integer percentage (e.g. `100%`).
  String get zoomPercentageLabel => '${(zoom * 100).round()}%';

  /// Human-readable page counter (`1 / 1`).
  String get pageCounterLabel => '${currentPageIndex + 1} / $totalPages';

  /// Returns a copy with overridden properties.
  WorkspaceState copyWith({
    InkToolKind? activeTool,
    String? documentTitle,
    DocumentKind? documentKind,
    int? currentPageIndex,
    int? totalPages,
    double? zoom,
    SaveState? saveState,
    bool? isSidebarOpen,
    bool? isPropertiesOpen,
    bool? isToolbarVisible,
    bool? isFullscreen,
    bool? canUndo,
    bool? canRedo,
    PointerKind? lastInputDevice,
    AppError? activeError,
    bool clearError = false,
  }) {
    return WorkspaceState(
      activeTool: activeTool ?? this.activeTool,
      documentTitle: documentTitle ?? this.documentTitle,
      documentKind: documentKind ?? this.documentKind,
      currentPageIndex: currentPageIndex ?? this.currentPageIndex,
      totalPages: totalPages ?? this.totalPages,
      zoom: zoom ?? this.zoom,
      saveState: saveState ?? this.saveState,
      isSidebarOpen: isSidebarOpen ?? this.isSidebarOpen,
      isPropertiesOpen: isPropertiesOpen ?? this.isPropertiesOpen,
      isToolbarVisible: isToolbarVisible ?? this.isToolbarVisible,
      isFullscreen: isFullscreen ?? this.isFullscreen,
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
      lastInputDevice: lastInputDevice ?? this.lastInputDevice,
      activeError: clearError ? null : (activeError ?? this.activeError),
    );
  }
}

/// Controller for workspace-level shell controls, tool selection, zoom, and
/// non-fatal error presentation.
final class WorkspaceController extends Notifier<WorkspaceState> {
  @override
  WorkspaceState build() => const WorkspaceState();

  /// Selects an active [InkToolKind].
  void selectTool(InkToolKind tool) {
    state = state.copyWith(activeTool: tool);
  }

  /// Sets active document context when opening or switching workspaces.
  void setDocumentContext({
    required String title,
    required DocumentKind kind,
    int totalPages = 1,
  }) {
    state = state.copyWith(
      documentTitle: title,
      documentKind: kind,
      currentPageIndex: 0,
      totalPages: totalPages < 1 ? 1 : totalPages,
      saveState: SaveState.saved,
      clearError: true,
    );
  }

  /// Adjusts zoom within [AppConstants.minZoom]..[AppConstants.maxZoom].
  void setZoom(double nextZoom) {
    final clamped =
        nextZoom.clamp(AppConstants.minZoom, AppConstants.maxZoom);
    state = state.copyWith(zoom: clamped);
  }

  /// Steps zoom in by 25%.
  void zoomIn() => setZoom(state.zoom * 1.25);

  /// Steps zoom out by 20%.
  void zoomOut() => setZoom(state.zoom / 1.25);

  /// Resets zoom to 100%.
  void resetZoom() => setZoom(AppConstants.defaultZoom);

  /// Jumps directly to [index] clamped within `[0, totalPages - 1]`.
  void setCurrentPageIndex(int index) {
    final maxIndex = state.totalPages > 0 ? state.totalPages - 1 : 0;
    final clamped = index.clamp(0, maxIndex);
    if (state.currentPageIndex != clamped) {
      state = state.copyWith(currentPageIndex: clamped);
    }
  }

  /// Updates the displayed page count and clamps `currentPageIndex`.
  void setTotalPages(int totalPages) {
    final safeTotal = totalPages < 1 ? 1 : totalPages;
    final clampedPage = state.currentPageIndex.clamp(0, safeTotal - 1);
    state = state.copyWith(
      totalPages: safeTotal,
      currentPageIndex: clampedPage,
    );
  }

  /// Updates the document title in the header bar.
  void setDocumentTitle(String title) {
    if (state.documentTitle != title) {
      state = state.copyWith(documentTitle: title);
    }
  }

  /// Updates save indicator status.
  void setSaveState(SaveState saveState) {
    if (state.saveState != saveState) {
      state = state.copyWith(saveState: saveState);
    }
  }

  /// Updates undo/redo button availability in the tool rail.
  void setHistoryAvailability({
    required bool canUndo,
    required bool canRedo,
  }) {
    if (state.canUndo != canUndo || state.canRedo != canRedo) {
      state = state.copyWith(canUndo: canUndo, canRedo: canRedo);
    }
  }

  /// Navigates to the previous page if available.
  void previousPage() {
    if (state.currentPageIndex > 0) {
      state = state.copyWith(currentPageIndex: state.currentPageIndex - 1);
    }
  }

  /// Navigates to the next page if available.
  void nextPage() {
    if (state.currentPageIndex + 1 < state.totalPages) {
      state = state.copyWith(currentPageIndex: state.currentPageIndex + 1);
    }
  }

  /// Toggles the left document/page sidebar.
  void toggleSidebar() {
    state = state.copyWith(isSidebarOpen: !state.isSidebarOpen);
  }

  /// Toggles the right properties inspector panel.
  void togglePropertiesPanel() {
    state = state.copyWith(isPropertiesOpen: !state.isPropertiesOpen);
  }

  /// Toggles the left vertical tool rail.
  void toggleToolbar() {
    state = state.copyWith(isToolbarVisible: !state.isToolbarVisible);
  }

  /// Toggles distraction-free fullscreen mode.
  void toggleFullscreen() {
    final entering = !state.isFullscreen;
    state = state.copyWith(
      isFullscreen: entering,
      isSidebarOpen: !entering,
    );
  }

  /// Records the latest pointer device type for the status bar indicator.
  void recordPointerKind(PointerKind kind) {
    if (state.lastInputDevice != kind) {
      state = state.copyWith(lastInputDevice: kind);
    }
  }

  /// Surfaces a recoverable [AppError] banner in the workspace.
  void reportError(AppError error) {
    state = state.copyWith(activeError: error, saveState: SaveState.error);
  }

  /// Dismisses the active error banner.
  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

/// Riverpod provider for [WorkspaceController].
final workspaceControllerProvider =
    NotifierProvider<WorkspaceController, WorkspaceState>(
  WorkspaceController.new,
);
