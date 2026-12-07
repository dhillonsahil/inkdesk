import 'dart:io';
import 'dart:typed_data';

import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Platform-safe filesystem abstraction using asynchronous I/O and validated paths.
abstract interface class FileSystemService {
  /// Returns the default user-visible directory for InkDesk notebooks/projects.
  Future<Result<String>> getDefaultDocumentsDirectory();

  /// Returns the platform-appropriate app-support directory for settings/metadata.
  Future<Result<String>> getAppSupportDirectory();

  /// Returns the platform-appropriate cache directory for PDF tiles and thumbnails.
  Future<Result<String>> getCacheDirectory();

  /// Checks whether a local file exists.
  Future<bool> fileExists(String path);

  /// Checks whether a local directory exists.
  Future<bool> directoryExists(String path);

  /// Ensures [path] exists as a directory on disk.
  Future<Result<void>> ensureDirectory(String path);

  /// Atomically writes [contents] to [path] via a temporary file and rename.
  Future<Result<void>> writeStringAtomically(String path, String contents);

  /// Reads UTF-8 string contents from [path] safely.
  Future<Result<String>> readString(String path);

  /// Reads raw binary bytes from [path] safely.
  Future<Result<Uint8List>> readBytes(String path);
}

/// Default local filesystem implementation backed by `dart:io` and `path_provider`.
final class LocalFileSystemService implements FileSystemService {
  /// Creates a [LocalFileSystemService], optionally overriding standard
  /// directories for isolated tests.
  const LocalFileSystemService({
    this.documentsDirectoryOverride,
    this.appSupportDirectoryOverride,
    this.cacheDirectoryOverride,
  });

  /// Optional test override for the user Documents directory.
  final String? documentsDirectoryOverride;

  /// Optional test override for the app-support directory.
  final String? appSupportDirectoryOverride;

  /// Optional test override for the cache directory.
  final String? cacheDirectoryOverride;

  @override
  Future<Result<String>> getDefaultDocumentsDirectory() async {
    try {
      final target = documentsDirectoryOverride != null
          ? Directory(documentsDirectoryOverride!)
          : Directory(
              p.join((await getApplicationDocumentsDirectory()).path, 'InkDesk'),
            );
      if (!await target.exists()) {
        await target.create(recursive: true);
      }
      return Success<String>(target.path);
    } on Object catch (e, st) {
      return Failure<String>(
        FileSystemError(
          message: 'Unable to access the user Documents directory.',
          recoverySuggestion:
              'Verify filesystem permissions or select another project folder in Settings.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<Result<String>> getAppSupportDirectory() async {
    try {
      final dir = appSupportDirectoryOverride != null
          ? Directory(appSupportDirectoryOverride!)
          : await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return Success<String>(dir.path);
    } on Object catch (e, st) {
      return Failure<String>(
        FileSystemError(
          message: 'Unable to access application support storage.',
          recoverySuggestion:
              'Ensure the local user profile directory is writable.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<Result<String>> getCacheDirectory() async {
    try {
      final cache = cacheDirectoryOverride != null
          ? Directory(cacheDirectoryOverride!)
          : Directory(
              p.join((await getApplicationCacheDirectory()).path, 'inkdesk_cache'),
            );
      if (!await cache.exists()) {
        await cache.create(recursive: true);
      }
      return Success<String>(cache.path);
    } on Object catch (e, st) {
      return Failure<String>(
        FileSystemError(
          message: 'Unable to access cache storage.',
          recoverySuggestion:
              'Check available disk space and temporary folder permissions.',
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<bool> fileExists(String path) => File(path).exists();

  @override
  Future<bool> directoryExists(String path) => Directory(path).exists();

  @override
  Future<Result<void>> ensureDirectory(String path) async {
    try {
      final dir = Directory(path);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return const Success<void>(null);
    } on Exception catch (e, st) {
      return Failure<void>(
        FileSystemError(
          message: 'Failed to create project directory.',
          recoverySuggestion: 'Verify write permissions for $path.',
          path: path,
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<Result<void>> writeStringAtomically(String path, String contents) async {
    try {
      final target = File(path);
      final parent = target.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      final tempFile = File('$path.tmp.${DateTime.now().microsecondsSinceEpoch}');
      await tempFile.writeAsString(contents, flush: true);
      if (await target.exists()) {
        await target.delete();
      }
      await tempFile.rename(path);
      return const Success<void>(null);
    } on Exception catch (e, st) {
      return Failure<void>(
        FileSystemError(
          message: 'Failed to write file safely.',
          recoverySuggestion:
              'Check free disk space, file locks, and write permissions for $path.',
          path: path,
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<Result<String>> readString(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) {
        return Failure<String>(
          FileSystemError(
            message: 'File not found.',
            recoverySuggestion:
                'Verify the file was not moved or deleted: $path',
            path: path,
          ),
        );
      }
      final content = await file.readAsString();
      return Success<String>(content);
    } on Exception catch (e, st) {
      return Failure<String>(
        FileSystemError(
          message: 'Failed to read file.',
          recoverySuggestion: 'Ensure the file is readable and not locked.',
          path: path,
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }

  @override
  Future<Result<Uint8List>> readBytes(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) {
        return Failure<Uint8List>(
          FileSystemError(
            message: 'File not found.',
            recoverySuggestion:
                'Verify the file was not moved or deleted: $path',
            path: path,
          ),
        );
      }
      final bytes = await file.readAsBytes();
      return Success<Uint8List>(bytes);
    } on Exception catch (e, st) {
      return Failure<Uint8List>(
        FileSystemError(
          message: 'Failed to read binary file.',
          recoverySuggestion: 'Ensure the file is readable and not locked.',
          path: path,
          technicalDetails: e.toString(),
          cause: e,
        ),
        stackTrace: st,
      );
    }
  }
}
