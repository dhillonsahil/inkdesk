import 'package:flutter_test/flutter_test.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';

void main() {
  group('Result & AppError', () {
    test('Success and Failure fold and map cleanly', () {
      const ok = Success<int>(21);
      final mapped = ok.map((value) => value * 2);

      expect(mapped.isSuccess, isTrue);
      expect(mapped.valueOrNull, 42);

      const err = Failure<int>(
        PdfLoadError(
          message: 'PDF is password protected.',
          recoverySuggestion: 'Enter the document password to unlock.',
          isPasswordProtected: true,
        ),
      );

      final output = err.fold(
        onSuccess: (v) => 'ok:$v',
        onFailure: (error, _) => (error as PdfLoadError).message,
      );
      expect(output, 'PDF is password protected.');
    });
  });

  group('InkDocument & NotebookPage', () {
    test('copyWith preserves immutability and updates saveState', () {
      final now = DateTime.utc(2026, 12, 7);
      final doc = InkDocument(
        id: 'doc-1',
        title: 'Linear Algebra Notes',
        kind: DocumentKind.customNotebook,
        pages: const <NotebookPage>[
          NotebookPage(
            id: 'page-1',
            index: 0,
            template: PageTemplateKind.dotGrid,
            backgroundPreset: PageBackgroundPreset.offWhiteCream,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );

      final modified = doc.copyWith(saveState: SaveState.unsavedChanges);
      expect(doc.saveState, SaveState.saved);
      expect(modified.saveState, SaveState.unsavedChanges);
      expect(modified.pageCount, 1);
      expect(modified.pages.first.template, PageTemplateKind.dotGrid);
    });
  });
}
