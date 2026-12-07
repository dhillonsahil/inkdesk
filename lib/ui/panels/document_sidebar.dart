import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/canvas/controllers/viewport_controller.dart';
import 'package:inkdesk/canvas/controllers/workspace_controller.dart';
import 'package:inkdesk/canvas/views/page_template_painter.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/documents/controllers/document_controller.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/documents/services/document_search_service.dart';
import 'package:inkdesk/ink/rendering/ink_painters.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:material_ui/material_ui.dart';

enum _SidebarTab { pages, bookmarks, outline, search }

/// Collapsible left sidebar housing live page thumbnails, bookmarks, PDF
/// outline navigation, local in-document search, and PDF text extraction.
class DocumentSidebar extends ConsumerStatefulWidget {
  /// Creates a [DocumentSidebar].
  const DocumentSidebar({super.key});

  @override
  ConsumerState<DocumentSidebar> createState() => _DocumentSidebarState();
}

class _DocumentSidebarState extends ConsumerState<DocumentSidebar> {
  _SidebarTab _tab = _SidebarTab.pages;
  String? _loadedOutlineSessionId;
  List<PdfOutlineEntry> _outlineEntries = const <PdfOutlineEntry>[];
  bool _loadingOutline = false;

  final TextEditingController _searchController = TextEditingController();
  List<DocumentSearchResult> _searchResults = const <DocumentSearchResult>[];
  bool _isSearching = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _ensureOutlineLoaded(String? sessionId) async {
    if (sessionId == null || _loadedOutlineSessionId == sessionId) {
      return;
    }
    _loadedOutlineSessionId = sessionId;
    setState(() => _loadingOutline = true);
    final result =
        await ref.read(documentSearchServiceProvider).loadOutline(sessionId);
    if (!mounted) {
      return;
    }
    setState(() {
      _loadingOutline = false;
      _outlineEntries = result.valueOrNull ?? const <PdfOutlineEntry>[];
    });
  }

  Future<void> _runSearch(
    InkDocument? doc,
    String? pdfSessionId,
    String query,
  ) async {
    if (doc == null || query.trim().isEmpty) {
      setState(() => _searchResults = const <DocumentSearchResult>[]);
      return;
    }
    setState(() => _isSearching = true);
    final hits = await ref.read(documentSearchServiceProvider).search(
          document: doc,
          query: query,
          pdfSessionId: pdfSessionId,
        );
    if (!mounted) {
      return;
    }
    setState(() {
      _isSearching = false;
      _searchResults = hits;
    });
  }

  Future<void> _openPageTextDialog(
    String? pdfSessionId,
    int pageIndex,
  ) async {
    final result = await ref
        .read(documentSearchServiceProvider)
        .extractPageText(pdfSessionId: pdfSessionId, pageIndex: pageIndex);
    if (!mounted) {
      return;
    }
    final text = result.valueOrNull ?? '';
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Page ${pageIndex + 1} Text'),
        content: SizedBox(
          width: 480,
          height: 320,
          child: text.trim().isEmpty
              ? const Center(
                  child: Text(
                    'No selectable text found on this page (it may be a scanned image or custom ink page).',
                  ),
                )
              : SingleChildScrollView(child: SelectableText(text)),
        ),
        actions: [
          if (text.trim().isNotEmpty)
            TextButton.icon(
              onPressed: () {
                unawaited(Clipboard.setData(ClipboardData(text: text)));
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Copied page text to clipboard.')),
                );
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy All'),
            ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceControllerProvider);
    final docState = ref.watch(documentControllerProvider);
    final doc = docState.activeDocument;
    final docController = ref.read(documentControllerProvider.notifier);
    final viewportController = ref.read(viewportControllerProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final pages = doc?.pages ?? const <NotebookPage>[];
    final canManagePages = doc?.kind == DocumentKind.customNotebook;

    if (_tab == _SidebarTab.outline &&
        docState.activePdfSessionId != _loadedOutlineSessionId) {
      unawaited(_ensureOutlineLoaded(docState.activePdfSessionId));
    }

    final headerLabel = switch (_tab) {
      _SidebarTab.pages =>
        'Pages (${pages.isEmpty ? workspace.totalPages : pages.length})',
      _SidebarTab.bookmarks => 'Bookmarks (${doc?.bookmarks.length ?? 0})',
      _SidebarTab.outline => 'PDF Outline',
      _SidebarTab.search => 'Search',
    };

    return Material(
      color: colorScheme.surface,
      child: Container(
        width: AppConstants.documentSidebarWidth,
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(color: theme.dividerColor),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _TabIconButton(
                    icon: Icons.collections_bookmark_outlined,
                    tooltip: 'Pages',
                    isSelected: _tab == _SidebarTab.pages,
                    onPressed: () => setState(() => _tab = _SidebarTab.pages),
                  ),
                  _TabIconButton(
                    icon: Icons.bookmark_outline,
                    tooltip: 'Bookmarks',
                    isSelected: _tab == _SidebarTab.bookmarks,
                    onPressed: () =>
                        setState(() => _tab = _SidebarTab.bookmarks),
                  ),
                  _TabIconButton(
                    icon: Icons.toc_outlined,
                    tooltip: 'PDF Outline',
                    isSelected: _tab == _SidebarTab.outline,
                    onPressed: () {
                      setState(() => _tab = _SidebarTab.outline);
                      unawaited(
                        _ensureOutlineLoaded(docState.activePdfSessionId),
                      );
                    },
                  ),
                  _TabIconButton(
                    icon: Icons.search,
                    tooltip: 'Search Document',
                    isSelected: _tab == _SidebarTab.search,
                    onPressed: () => setState(() => _tab = _SidebarTab.search),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      headerLabel,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_tab == _SidebarTab.pages && canManagePages)
                    IconButton(
                      tooltip: 'Add Page',
                      icon: const Icon(Icons.note_add_outlined, size: 19),
                      onPressed: () => docController.insertPage(
                        afterIndex: workspace.currentPageIndex,
                      ),
                    ),
                  if (_tab == _SidebarTab.bookmarks && doc != null)
                    IconButton(
                      tooltip: 'Bookmark Current Page',
                      icon: const Icon(Icons.bookmark_add_outlined, size: 19),
                      onPressed: () => docController.toggleBookmarkOnPage(
                        workspace.currentPageIndex,
                      ),
                    ),
                  if (_tab == _SidebarTab.search &&
                      doc?.kind == DocumentKind.pdfNotebook)
                    IconButton(
                      tooltip: 'Extract / Copy Current Page Text',
                      icon: const Icon(Icons.text_snippet_outlined, size: 18),
                      onPressed: () => unawaited(
                        _openPageTextDialog(
                          docState.activePdfSessionId,
                          workspace.currentPageIndex,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: switch (_tab) {
                _SidebarTab.pages => pages.isEmpty
                    ? Center(
                        child: Text(
                          '${workspace.totalPages} page(s)',
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.all(10),
                        buildDefaultDragHandles: false,
                        itemCount: pages.length,
                        onReorderItem: (oldIndex, newIndex) {
                          if (canManagePages) {
                            docController.reorderPage(oldIndex, newIndex);
                          }
                        },
                        itemBuilder: (context, index) {
                          final page = pages[index];
                          final isCurrent =
                              index == workspace.currentPageIndex;

                          return _PageThumbnailCard(
                            key: ValueKey<String>(page.id),
                            page: page,
                            index: index,
                            isCurrent: isCurrent,
                            canManagePages: canManagePages,
                            canDelete: pages.length > 1,
                            onTap: () =>
                                viewportController.goToPage(pages, index),
                            onDuplicate: () =>
                                docController.duplicatePage(index),
                            onRotate: () => docController.rotatePage(index),
                            onDelete: () => docController.deletePage(index),
                          );
                        },
                      ),
                _SidebarTab.bookmarks => _BookmarksView(
                    bookmarks: doc?.bookmarks ?? const <DocumentBookmark>[],
                    onSelectPage: (idx) =>
                        viewportController.goToPage(pages, idx),
                    onDelete: docController.removeBookmark,
                  ),
                _SidebarTab.outline => _OutlineView(
                    isLoading: _loadingOutline,
                    isPdf: doc?.kind == DocumentKind.pdfNotebook,
                    entries: _outlineEntries,
                    onSelectPage: (idx) {
                      if (idx >= 0 && idx < pages.length) {
                        viewportController.goToPage(pages, idx);
                      }
                    },
                  ),
                _SidebarTab.search => Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: TextField(
                          controller: _searchController,
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search, size: 18),
                            hintText: 'Find in text notes or PDF…',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (q) => unawaited(
                            _runSearch(doc, docState.activePdfSessionId, q),
                          ),
                        ),
                      ),
                      if (_isSearching)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: LinearProgressIndicator(),
                        )
                      else
                        Expanded(
                          child: _searchResults.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                      _searchController.text.trim().isEmpty
                                          ? 'Type to search text boxes, notes, or PDF text.'
                                          : 'No local matches found.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: _searchResults.length,
                                  itemBuilder: (context, index) {
                                    final hit = _searchResults[index];
                                    return ListTile(
                                      dense: true,
                                      title: Text(
                                        'Page ${hit.pageIndex + 1} • ${hit.source.label}',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        hit.snippet,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onTap: () => viewportController.goToPage(
                                        pages,
                                        hit.pageIndex,
                                      ),
                                    );
                                  },
                                ),
                        ),
                    ],
                  ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TabIconButton extends StatelessWidget {
  const _TabIconButton({
    required this.icon,
    required this.tooltip,
    required this.isSelected,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      isSelected: isSelected,
      style: isSelected
          ? IconButton.styleFrom(
              backgroundColor: colorScheme.primaryContainer,
              foregroundColor: colorScheme.onPrimaryContainer,
            )
          : null,
      icon: Icon(icon, size: 18),
      onPressed: onPressed,
    );
  }
}

class _BookmarksView extends StatelessWidget {
  const _BookmarksView({
    required this.bookmarks,
    required this.onSelectPage,
    required this.onDelete,
  });

  final List<DocumentBookmark> bookmarks;
  final void Function(int pageIndex) onSelectPage;
  final void Function(String bookmarkId) onDelete;

  @override
  Widget build(BuildContext context) {
    if (bookmarks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'No bookmarks yet.\nClick the bookmark icon in the header bar or above to mark a page.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    return ListView.builder(
      itemCount: bookmarks.length,
      itemBuilder: (context, index) {
        final item = bookmarks[index];
        return ListTile(
          dense: true,
          leading: const Icon(Icons.bookmark, size: 18),
          title: Text(item.label),
          subtitle: Text('Page ${item.pageIndex + 1}'),
          trailing: IconButton(
            tooltip: 'Remove Bookmark',
            icon: const Icon(Icons.close, size: 16),
            onPressed: () => onDelete(item.id),
          ),
          onTap: () => onSelectPage(item.pageIndex),
        );
      },
    );
  }
}

class _OutlineView extends StatelessWidget {
  const _OutlineView({
    required this.isLoading,
    required this.isPdf,
    required this.entries,
    required this.onSelectPage,
  });

  final bool isLoading;
  final bool isPdf;
  final List<PdfOutlineEntry> entries;
  final void Function(int pageIndex) onSelectPage;

  @override
  Widget build(BuildContext context) {
    if (!isPdf) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Outline / Table of Contents is available for PDF documents.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'This PDF does not contain an embedded outline.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
    }
    return ListView.builder(
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final node = entries[index];
        return ListTile(
          dense: true,
          contentPadding: EdgeInsets.only(
            left: 12.0 + (node.level.clamp(0, 4) * 12.0),
            right: 8,
          ),
          title: Text(
            node.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: node.pageIndex >= 0
              ? Text(
                  '${node.pageIndex + 1}',
                  style: Theme.of(context).textTheme.labelSmall,
                )
              : null,
          onTap: node.pageIndex >= 0
              ? () => onSelectPage(node.pageIndex)
              : null,
        );
      },
    );
  }
}

class _PageThumbnailCard extends StatelessWidget {
  const _PageThumbnailCard({
    required this.page,
    required this.index,
    required this.isCurrent,
    required this.canManagePages,
    required this.canDelete,
    required this.onTap,
    required this.onDuplicate,
    required this.onRotate,
    required this.onDelete,
    super.key,
  });

  final NotebookPage page;
  final int index;
  final bool isCurrent;
  final bool canManagePages;
  final bool canDelete;
  final VoidCallback onTap;
  final VoidCallback onDuplicate;
  final VoidCallback onRotate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final quarterTurns = page.rotation.degrees ~/ 90;
    final isLandscape = quarterTurns.isOdd
        ? page.height > page.width
        : page.width > page.height;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: isCurrent ? colorScheme.primary : theme.dividerColor,
          width: isCurrent ? 1.8 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              ExcludeSemantics(
                child: RepaintBoundary(
                  child: AspectRatio(
                    aspectRatio: isLandscape ? 1.35 : 0.72,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: RotatedBox(
                        quarterTurns: quarterTurns,
                        child: FittedBox(
                          child: SizedBox(
                            width: page.width,
                            height: page.height,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CustomPaint(
                                  painter: PageTemplatePainter(
                                    page: page,
                                    isThumbnail: true,
                                  ),
                                ),
                                CustomPaint(
                                  painter: CompletedAnnotationsPainter(
                                    annotations: page.annotations,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (canManagePages)
                    ReorderableDragStartListener(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.drag_indicator,
                          size: 16,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      'Page ${index + 1}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight:
                            isCurrent ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (canManagePages)
                    PopupMenuButton<String>(
                      tooltip: 'Page Actions',
                      padding: EdgeInsets.zero,
                      iconSize: 16,
                      onSelected: (action) {
                        switch (action) {
                          case 'duplicate':
                            onDuplicate();
                          case 'rotate':
                            onRotate();
                          case 'delete':
                            onDelete();
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'duplicate',
                          child: Text('Duplicate Page'),
                        ),
                        const PopupMenuItem(
                          value: 'rotate',
                          child: Text('Rotate 90° CW'),
                        ),
                        if (canDelete)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete Page'),
                          ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
