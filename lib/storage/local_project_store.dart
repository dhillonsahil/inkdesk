import 'dart:convert';
import 'dart:io';

import 'package:inkdesk/annotations/models/annotation_models.dart';
import 'package:inkdesk/annotations/rendering/page_image_layer.dart';
import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/storage/annotation_codec.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:inkdesk/storage/project_store.dart';
import 'package:path/path.dart' as p;

/// Folder-based `.inkdesk` project persistence using atomic file writes.
final class LocalProjectStore implements ProjectStore {
  /// Creates a [LocalProjectStore].
  const LocalProjectStore(
    this._fs, {
    this.stagedAssets,
  });

  final FileSystemService _fs;

  /// Optional in-memory staged image store flushed to `assets/` on save.
  final StagedImageAssets? stagedAssets;

  static const _manifestFileName = 'manifest.json';
  static const _pagesDirName = 'pages';
  static const _assetsDirName = 'assets';

  @override
  Future<Result<void>> writeProject(
    InkDocument document,
    String projectDirectoryPath,
  ) async {
    final ensureRoot = await _fs.ensureDirectory(projectDirectoryPath);
    if (ensureRoot.isFailure) {
      return ensureRoot;
    }

    final pagesDir = p.join(projectDirectoryPath, _pagesDirName);
    final ensurePages = await _fs.ensureDirectory(pagesDir);
    if (ensurePages.isFailure) {
      return ensurePages;
    }

    if (stagedAssets != null && stagedAssets!.entries.isNotEmpty) {
      final assetsDir = p.join(projectDirectoryPath, _assetsDirName);
      await _fs.ensureDirectory(assetsDir);
      for (final entry in stagedAssets!.entries.entries) {
        final targetPath = p.join(projectDirectoryPath, entry.key);
        final file = File(targetPath);
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
        await file.writeAsBytes(entry.value, flush: true);
      }
    }

    // Write per-page annotation payloads atomically first.
    for (final page in document.pages) {
      final pagePath = p.join(pagesDir, '${page.id}.json');
      final pageJson = JsonAnnotationCodec.encodePageAnnotations(page);
      final pageWrite = await _fs.writeStringAtomically(pagePath, pageJson);
      if (pageWrite.isFailure) {
        return pageWrite;
      }
    }

    // Backup previous manifest before overwriting so interrupted saves remain recoverable.
    final manifestPath = p.join(projectDirectoryPath, _manifestFileName);
    if (await _fs.fileExists(manifestPath)) {
      final prior = await _fs.readString(manifestPath);
      if (prior case Success<String>(:final value)) {
        await _fs.writeStringAtomically('$manifestPath.bak', value);
      }
    }

    // Write manifest last so a partial page write never points to missing data.
    final manifestJson = JsonAnnotationCodec.encodeManifest(document);
    return _fs.writeStringAtomically(manifestPath, manifestJson);
  }

  @override
  Future<Result<InkDocument>> readProject(String projectDirectoryPath) async {
    final exists = await _fs.directoryExists(projectDirectoryPath);
    if (!exists) {
      return Failure<InkDocument>(
        FileSystemError(
          message: 'Project folder was not found.',
          recoverySuggestion:
              'Verify the .inkdesk folder was not moved or deleted.',
          path: projectDirectoryPath,
        ),
      );
    }

    final manifestPath = p.join(projectDirectoryPath, _manifestFileName);
    final manifestResult = await _fs.readString(manifestPath);
    if (manifestResult case Failure<String>(:final error, :final stackTrace)) {
      return Failure<InkDocument>(error, stackTrace: stackTrace);
    }

    final primaryRaw = (manifestResult as Success<String>).value;
    final primaryAttempt =
        await _decodeProjectFromManifest(projectDirectoryPath, primaryRaw);
    if (primaryAttempt.isSuccess) {
      return primaryAttempt;
    }

    final backupPath = '$manifestPath.bak';
    if (await _fs.fileExists(backupPath)) {
      final backupRaw = await _fs.readString(backupPath);
      if (backupRaw case Success<String>(:final value)) {
        final backupAttempt =
            await _decodeProjectFromManifest(projectDirectoryPath, value);
        if (backupAttempt.isSuccess) {
          return backupAttempt;
        }
      }
    }
    return primaryAttempt;
  }

  Future<Result<InkDocument>> _decodeProjectFromManifest(
    String projectDirectoryPath,
    String manifestRaw,
  ) async {

    try {
      // Pre-scan page IDs from manifest to load each page annotation file.
      final decoded = jsonDecode(manifestRaw);
      final annotationsByPage = <String, List<AnnotationObject>>{};
      if (decoded is Map<String, Object?> &&
          decoded['pages'] is List<Object?>) {
        for (final rawPage in decoded['pages']! as List<Object?>) {
          if (rawPage is Map<String, Object?> && rawPage['id'] is String) {
            final pageId = rawPage['id']! as String;
            final pageFile = p.join(
              projectDirectoryPath,
              _pagesDirName,
              '$pageId.json',
            );
            if (await _fs.fileExists(pageFile)) {
              final pageRaw = await _fs.readString(pageFile);
              if (pageRaw case Success<String>(:final value)) {
                annotationsByPage[pageId] =
                    JsonAnnotationCodec.decodePageAnnotations(value);
              }
            }
          }
        }
      }

      final doc = JsonAnnotationCodec.decodeManifest(
        manifestRaw,
        projectPath: projectDirectoryPath,
        annotationsByPage: annotationsByPage,
      );
      return Success<InkDocument>(doc);
    } on AppError catch (e, st) {
      return Failure<InkDocument>(e, stackTrace: st);
    } on FormatException catch (e, st) {
      return Failure<InkDocument>(
        CorruptProjectError(
          message: 'Project files contain malformed JSON.',
          recoverySuggestion:
              'Restore the project from a backup or open another document.',
          technicalDetails: e.message,
          cause: e,
        ),
        stackTrace: st,
      );
    } on Exception catch (e, st) {
      return Failure<InkDocument>(
        CorruptProjectError(
          message: 'Unable to open .inkdesk project.',
          recoverySuggestion:
              'Check folder permissions and verify manifest.json is intact.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }
}
