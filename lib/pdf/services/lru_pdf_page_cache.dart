import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';

/// Cache key identifying a rasterized PDF page at a discrete pixel size and
/// rotation.
@immutable
final class PdfPageCacheKey {
  /// Creates a [PdfPageCacheKey].
  const PdfPageCacheKey({
    required this.documentId,
    required this.pageIndex,
    required this.widthPx,
    required this.heightPx,
    this.rotationDegrees = 0,
  });

  /// Opened PDF session/document identifier.
  final String documentId;

  /// Zero-based page index.
  final int pageIndex;

  /// Physical bitmap width in pixels.
  final int widthPx;

  /// Physical bitmap height in pixels.
  final int heightPx;

  /// Applied rotation in degrees.
  final int rotationDegrees;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PdfPageCacheKey &&
            other.documentId == documentId &&
            other.pageIndex == pageIndex &&
            other.widthPx == widthPx &&
            other.heightPx == heightPx &&
            other.rotationDegrees == rotationDegrees;
  }

  @override
  int get hashCode => Object.hash(
        documentId,
        pageIndex,
        widthPx,
        heightPx,
        rotationDegrees,
      );
}

/// Memory-bounded Least-Recently-Used cache of rendered PDF page bitmaps.
final class LruPdfPageCache {
  /// Creates an [LruPdfPageCache] capped at [maxBytes] (defaults to 128 MiB).
  LruPdfPageCache({this.maxBytes = 128 * 1024 * 1024})
      : assert(maxBytes > 0, 'maxBytes must be positive');

  /// Maximum retained pixel buffer memory in bytes.
  final int maxBytes;

  final LinkedHashMap<PdfPageCacheKey, PdfRenderedPage> _entries =
      LinkedHashMap<PdfPageCacheKey, PdfRenderedPage>();
  int _currentBytes = 0;

  /// Total bytes currently held in cache.
  int get currentBytes => _currentBytes;

  /// Number of cached page entries.
  int get entryCount => _entries.length;

  /// Looks up [key] and promotes it to most-recently-used if found.
  PdfRenderedPage? get(PdfPageCacheKey key) {
    final existing = _entries.remove(key);
    if (existing == null) {
      return null;
    }
    _entries[key] = existing;
    return existing;
  }

  /// Stores [page] under [key], evicting least-recently-used entries until
  /// [_currentBytes] fits inside [maxBytes].
  void put(PdfPageCacheKey key, PdfRenderedPage page) {
    final byteSize = page.rgbaBytes.lengthInBytes;
    if (byteSize > maxBytes) {
      return;
    }

    final previous = _entries.remove(key);
    if (previous != null) {
      _currentBytes -= previous.rgbaBytes.lengthInBytes;
    }

    while (_currentBytes + byteSize > maxBytes && _entries.isNotEmpty) {
      final oldestKey = _entries.keys.first;
      final oldest = _entries.remove(oldestKey)!;
      _currentBytes -= oldest.rgbaBytes.lengthInBytes;
    }

    _entries[key] = page;
    _currentBytes += byteSize;
  }

  /// Removes all cached entries for [documentId].
  void clearDocument(String documentId) {
    final keys = _entries.keys
        .where((k) => k.documentId == documentId)
        .toList();
    for (final key in keys) {
      final removed = _entries.remove(key);
      if (removed != null) {
        _currentBytes -= removed.rgbaBytes.lengthInBytes;
      }
    }
  }

  /// Clears the entire cache.
  void clearAll() {
    _entries.clear();
    _currentBytes = 0;
  }
}
