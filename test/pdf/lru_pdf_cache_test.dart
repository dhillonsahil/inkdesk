import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/pdf/models/pdf_models.dart';
import 'package:inkdesk/pdf/services/lru_pdf_page_cache.dart';

PdfRenderedPage _page(int index, int bytes) {
  return PdfRenderedPage(
    pageIndex: index,
    widthPx: 10,
    heightPx: 10,
    rgbaBytes: Uint8List(bytes),
    renderGeneration: 1,
  );
}

void main() {
  group('LruPdfPageCache', () {
    test('evicts least-recently-used pages when maxBytes is exceeded', () {
      final cache = LruPdfPageCache(maxBytes: 250);
      const k1 = PdfPageCacheKey(
        documentId: 'doc1',
        pageIndex: 0,
        widthPx: 10,
        heightPx: 10,
      );
      const k2 = PdfPageCacheKey(
        documentId: 'doc1',
        pageIndex: 1,
        widthPx: 10,
        heightPx: 10,
      );
      const k3 = PdfPageCacheKey(
        documentId: 'doc1',
        pageIndex: 2,
        widthPx: 10,
        heightPx: 10,
      );

      cache
        ..put(k1, _page(0, 100))
        ..put(k2, _page(1, 100));
      expect(cache.currentBytes, 200);

      // Access k1 so k2 becomes least-recently-used.
      expect(cache.get(k1), isNotNull);

      cache.put(k3, _page(2, 100));
      expect(cache.currentBytes, 200);
      expect(cache.get(k1), isNotNull);
      expect(cache.get(k2), isNull);
      expect(cache.get(k3), isNotNull);

      cache.clearDocument('doc1');
      expect(cache.entryCount, 0);
      expect(cache.currentBytes, 0);
    });
  });
}
