import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:material_ui/material_ui.dart';

enum _ExportRangeOption { allPages, currentPage }

/// Asynchronous export dialog supporting flattened PDF and per-page PNG export
/// with DPI selection, page range, progress feedback, and cancellation.
class ExportDialog extends ConsumerStatefulWidget {
  /// Creates an [ExportDialog].
  const ExportDialog({
    required this.document,
    required this.currentPageIndex,
    super.key,
  });

  /// Active document to export.
  final InkDocument document;

  /// Active zero-based page index.
  final int currentPageIndex;

  /// Shows the export modal.
  static Future<void> show(
    BuildContext context, {
    required InkDocument document,
    required int currentPageIndex,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExportDialog(
        document: document,
        currentPageIndex: currentPageIndex,
      ),
    );
  }

  @override
  ConsumerState<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends ConsumerState<ExportDialog> {
  ExportFormat _format = ExportFormat.flattenedPdf;
  _ExportRangeOption _range = _ExportRangeOption.allPages;
  int _dpi = 150;
  bool _includeAnnotations = true;

  bool _isExporting = false;
  ExportProgress? _progress;
  CancellationToken? _cancellationToken;
  String? _errorMessage;

  Future<void> _startExport() async {
    final picker = ref.read(filePickerServiceProvider);
    final outputPath = _format == ExportFormat.flattenedPdf
        ? await picker.pickExportPdfPath(suggestedTitle: widget.document.title)
        : await picker.pickExportPngDirectory();

    if (outputPath == null || !mounted) {
      return;
    }

    final pageIndices = _range == _ExportRangeOption.currentPage
        ? <int>[widget.currentPageIndex]
        : List<int>.generate(widget.document.pageCount, (i) => i);

    final token = CancellationToken();
    setState(() {
      _isExporting = true;
      _cancellationToken = token;
      _errorMessage = null;
      _progress = ExportProgress(
        completedPages: 0,
        totalPages: pageIndices.length,
        statusMessage: 'Starting export…',
      );
    });

    final exportService = ref.read(exportServiceProvider);
    final result = await exportService.exportDocument(
      document: widget.document,
      options: ExportOptions(
        outputPath: outputPath,
        format: _format,
        pageIndices: pageIndices,
        includeAnnotations: _includeAnnotations,
        dpi: _dpi,
      ),
      cancellationToken: token,
      onProgress: (progress) {
        if (mounted) {
          setState(() => _progress = progress);
        }
      },
    );

    if (!mounted) {
      return;
    }

    result.fold(
      onSuccess: (savedPath) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported to $savedPath')),
        );
      },
      onFailure: (error, _) {
        setState(() {
          _isExporting = false;
          _cancellationToken = null;
          _errorMessage = error is AppError
              ? '${error.message} ${error.recoverySuggestion}'
              : error.toString();
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Export Document'),
      content: SizedBox(
        width: 430,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!_isExporting) ...[
              SegmentedButton<ExportFormat>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ExportFormat.flattenedPdf,
                    label: Text('Flattened PDF'),
                  ),
                  ButtonSegment(
                    value: ExportFormat.pngImages,
                    label: Text('PNG Images'),
                  ),
                ],
                selected: <ExportFormat>{_format},
                onSelectionChanged: (sel) =>
                    setState(() => _format = sel.first),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<_ExportRangeOption>(
                initialValue: _range,
                decoration: const InputDecoration(
                  labelText: 'Page Range',
                  border: OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(
                    value: _ExportRangeOption.allPages,
                    child: Text('All Pages (${widget.document.pageCount})'),
                  ),
                  DropdownMenuItem(
                    value: _ExportRangeOption.currentPage,
                    child: Text('Current Page (${widget.currentPageIndex + 1})'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _range = val);
                  }
                },
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: _dpi,
                decoration: const InputDecoration(
                  labelText: 'Render Quality (DPI)',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 96, child: Text('96 DPI (Fast)')),
                  DropdownMenuItem(
                    value: 150,
                    child: Text('150 DPI (Balanced)'),
                  ),
                  DropdownMenuItem(value: 300, child: Text('300 DPI (Print)')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _dpi = val);
                  }
                },
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Include Annotations'),
                value: _includeAnnotations,
                onChanged: (v) => setState(() => _includeAnnotations = v),
              ),
            ] else ...[
              Text(_progress?.statusMessage ?? 'Exporting…'),
              const SizedBox(height: 12),
              LinearProgressIndicator(value: _progress?.fraction),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (_isExporting)
          TextButton(
            onPressed: () => _cancellationToken?.cancel(),
            child: const Text('Cancel Export'),
          )
        else ...[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () => unawaited(_startExport()),
            child: const Text('Export…'),
          ),
        ],
      ],
    );
  }
}
