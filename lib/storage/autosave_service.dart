import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:inkdesk/storage/project_store.dart';
import 'package:path/path.dart' as p;

/// Metadata describing an unrecovered local autosave snapshot.
@immutable
final class RecoverySnapshotEntry {
  /// Creates a [RecoverySnapshotEntry].
  const RecoverySnapshotEntry({
    required this.documentId,
    required this.title,
    required this.snapshotPath,
    required this.savedAt,
    required this.pageCount,
    this.originalProjectPath,
  });

  /// Reconstructs from decoded JSON.
  factory RecoverySnapshotEntry.fromJson(Map<String, Object?> json) {
    return RecoverySnapshotEntry(
      documentId: json['documentId'] as String? ?? '',
      title: json['title'] as String? ?? 'Untitled',
      snapshotPath: json['snapshotPath'] as String? ?? '',
      originalProjectPath: json['originalProjectPath'] as String?,
      savedAt:
          DateTime.tryParse(json['savedAt'] as String? ?? '') ??
          DateTime.now().toUtc(),
      pageCount: (json['pageCount'] as num?)?.toInt() ?? 1,
    );
  }

  /// Identifier of the recovered document.
  final String documentId;

  /// Title at snapshot time.
  final String title;

  /// Recovery `.inkdesk` directory path under app support `.recovery/`.
  final String snapshotPath;

  /// Original `.inkdesk` project path, if any.
  final String? originalProjectPath;

  /// Timestamp when snapshot was written.
  final DateTime savedAt;

  /// Page count inside snapshot.
  final int pageCount;

  /// Serializes to JSON map.
  Map<String, Object?> toJson() => <String, Object?>{
        'documentId': documentId,
        'title': title,
        'snapshotPath': snapshotPath,
        'originalProjectPath': originalProjectPath,
        'savedAt': savedAt.toUtc().toIso8601String(),
        'pageCount': pageCount,
      };
}

/// Manages local debounced autosave snapshots under `<appSupport>/.recovery/`
/// so unsaved work can be recovered after an unexpected shutdown.
final class AutosaveRecoveryService {
  /// Creates an [AutosaveRecoveryService].
  AutosaveRecoveryService({
    required FileSystemService fileSystem,
    required ProjectStore projectStore,
  })  : _fs = fileSystem,
        _store = projectStore;

  final FileSystemService _fs;
  final ProjectStore _store;
  Timer? _debounceTimer;

  static const _recoveryFolderName = '.recovery';
  static const _indexFileName = 'recovery_index.json';

  /// Schedules a debounced recovery snapshot write after [intervalSeconds].
  void scheduleSnapshot(
    InkDocument document, {
    required int intervalSeconds,
  }) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(
      Duration(seconds: intervalSeconds.clamp(5, 600)),
      () => unawaited(writeRecoverySnapshot(document)),
    );
  }

  /// Cancels any pending scheduled autosave timer.
  void cancelPendingTimer() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
  }

  /// Immediately writes a recovery snapshot for [document] into `.recovery/`.
  Future<Result<RecoverySnapshotEntry>> writeRecoverySnapshot(
    InkDocument document,
  ) async {
    final dirResult = await _recoveryRoot();
    if (dirResult case Failure<String>(:final error, :final stackTrace)) {
      return Failure<RecoverySnapshotEntry>(error, stackTrace: stackTrace);
    }
    final recoveryRoot = (dirResult as Success<String>).value;
    await _fs.ensureDirectory(recoveryRoot);

    final snapshotDir = p.join(recoveryRoot, '${document.id}.recovery');
    final writeResult = await _store.writeProject(document, snapshotDir);
    if (writeResult case Failure<void>(:final error, :final stackTrace)) {
      return Failure<RecoverySnapshotEntry>(error, stackTrace: stackTrace);
    }

    final entry = RecoverySnapshotEntry(
      documentId: document.id,
      title: document.title,
      snapshotPath: snapshotDir,
      originalProjectPath: document.projectPath,
      savedAt: DateTime.now().toUtc(),
      pageCount: document.pageCount,
    );

    final existing = await listPendingRecoveries();
    final updated = <RecoverySnapshotEntry>[
      entry,
      ...existing.where((e) => e.documentId != document.id),
    ];
    await _writeIndex(recoveryRoot, updated);
    return Success<RecoverySnapshotEntry>(entry);
  }

  /// Removes recovery metadata for [documentId] (e.g. after clean manual save).
  Future<void> clearRecovery(String documentId) async {
    cancelPendingTimer();
    final dirResult = await _recoveryRoot();
    if (dirResult case Failure<String>()) {
      return;
    }
    final recoveryRoot = (dirResult as Success<String>).value;
    final existing = await listPendingRecoveries();
    final remaining =
        existing.where((e) => e.documentId != documentId).toList();
    if (remaining.length != existing.length) {
      await _writeIndex(recoveryRoot, remaining);
    }
  }

  /// Lists all unrecovered local snapshots available on disk.
  Future<List<RecoverySnapshotEntry>> listPendingRecoveries() async {
    final dirResult = await _recoveryRoot();
    if (dirResult case Failure<String>()) {
      return const <RecoverySnapshotEntry>[];
    }
    final indexPath = p.join(
      (dirResult as Success<String>).value,
      _indexFileName,
    );
    if (!await _fs.fileExists(indexPath)) {
      return const <RecoverySnapshotEntry>[];
    }
    final raw = await _fs.readString(indexPath);
    if (raw case Failure<String>()) {
      return const <RecoverySnapshotEntry>[];
    }
    try {
      final decoded = jsonDecode((raw as Success<String>).value);
      if (decoded is! List<Object?>) {
        return const <RecoverySnapshotEntry>[];
      }
      return decoded
          .whereType<Map<String, Object?>>()
          .map(RecoverySnapshotEntry.fromJson)
          .where((e) => e.documentId.isNotEmpty && e.snapshotPath.isNotEmpty)
          .toList();
    } on FormatException {
      return const <RecoverySnapshotEntry>[];
    }
  }

  /// Restores an [InkDocument] from a recovery [entry], preserving its
  /// original `projectPath` and marking it unsaved so the user can review/save.
  Future<Result<InkDocument>> restoreSnapshot(
    RecoverySnapshotEntry entry,
  ) async {
    final result = await _store.readProject(entry.snapshotPath);
    return result.map(
      (doc) => InkDocument(
        id: doc.id,
        title: doc.title,
        kind: doc.kind,
        sourcePdfPath: doc.sourcePdfPath,
        projectPath: entry.originalProjectPath,
        pages: doc.pages,
        createdAt: doc.createdAt,
        updatedAt: doc.updatedAt,
        schemaVersion: doc.schemaVersion,
        saveState: SaveState.unsavedChanges,
        isInfiniteCanvas: doc.isInfiniteCanvas,
        bookmarks: doc.bookmarks,
      ),
    );
  }

  Future<Result<String>> _recoveryRoot() async {
    final support = await _fs.getAppSupportDirectory();
    return support.map((dir) => p.join(dir, _recoveryFolderName));
  }

  Future<void> _writeIndex(
    String recoveryRoot,
    List<RecoverySnapshotEntry> entries,
  ) async {
    await _fs.writeStringAtomically(
      p.join(recoveryRoot, _indexFileName),
      const JsonEncoder.withIndent('  ')
          .convert(entries.map((e) => e.toJson()).toList()),
    );
  }

  /// Disposes pending timers.
  void dispose() => cancelPendingTimer();
}

/// Provider for [AutosaveRecoveryService].
final autosaveRecoveryServiceProvider = Provider<AutosaveRecoveryService>((ref) {
  final service = AutosaveRecoveryService(
    fileSystem: ref.watch(fileSystemServiceProvider),
    projectStore: ref.watch(projectStoreProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});
