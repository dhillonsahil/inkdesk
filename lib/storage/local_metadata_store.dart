import 'dart:convert';

import 'package:inkdesk/core/errors/app_error.dart';
import 'package:inkdesk/core/result.dart';
import 'package:inkdesk/documents/models/document_models.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Local-first metadata store for recent documents and small application flags.
abstract interface class LocalMetadataStore {
  /// Returns up to [limit] most recently opened projects sorted descending.
  Future<Result<List<RecentDocumentEntry>>> listRecentDocuments({
    int limit = 25,
  });

  /// Upserts a [RecentDocumentEntry] in local metadata storage.
  Future<Result<void>> upsertRecentDocument(RecentDocumentEntry entry);

  /// Removes a project entry by [documentId].
  Future<Result<void>> removeRecentDocument(String documentId);

  /// Reads a string flag by [key], or `null` when absent.
  Future<String?> getFlag(String key);

  /// Writes a string flag by [key].
  Future<void> setFlag(String key, String value);
}

/// SQLite-backed implementation of [LocalMetadataStore] with automatic fallback
/// to [FileSystemService] JSON storage if the native SQLite library cannot be
/// loaded on the host environment.
final class SqliteMetadataStore implements LocalMetadataStore {
  /// Creates a [SqliteMetadataStore].
  SqliteMetadataStore({
    required FileSystemService fileSystem,
    this.enableNativeSqlite = true,
    this.inMemoryForTest = false,
  }) : _fs = fileSystem;

  final FileSystemService _fs;

  /// Whether native SQLite file DB should be opened when backed by
  /// [LocalFileSystemService].
  final bool enableNativeSqlite;

  /// When true, opens an in-memory SQLite database (`:memory:`) for tests.
  final bool inMemoryForTest;

  sqlite.Database? _db;
  bool _sqliteUnavailable = false;

  static const _dbFileName = 'inkdesk_meta.db';
  static const _recentsJsonName = 'recent_documents.json';
  static const _flagsJsonName = 'app_flags.json';

  Future<sqlite.Database?> _openDb() async {
    if (_sqliteUnavailable) {
      return null;
    }
    if (_db != null) {
      return _db;
    }

    if (!inMemoryForTest &&
        (!enableNativeSqlite || _fs is! LocalFileSystemService)) {
      _sqliteUnavailable = true;
      return null;
    }

    try {
      final sqlite.Database db;
      if (inMemoryForTest) {
        db = sqlite.sqlite3.openInMemory();
      } else {
        final supportResult = await _fs.getAppSupportDirectory();
        if (supportResult case Failure<String>()) {
          _sqliteUnavailable = true;
          return null;
        }
        final supportDir = (supportResult as Success<String>).value;
        await _fs.ensureDirectory(supportDir);
        final dbPath = p.join(supportDir, _dbFileName);
        db = sqlite.sqlite3.open(dbPath);
      }

      db
        ..execute('''
          CREATE TABLE IF NOT EXISTS recent_documents (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            kind TEXT NOT NULL,
            path TEXT NOT NULL UNIQUE,
            last_opened_at TEXT NOT NULL,
            page_count INTEGER NOT NULL DEFAULT 1,
            thumbnail_path TEXT
          );
        ''')
        ..execute('''
          CREATE TABLE IF NOT EXISTS app_flags (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          );
        ''');
      _db = db;
      return db;
    } on Object {
      _sqliteUnavailable = true;
      return null;
    }
  }

  /// Releases the underlying SQLite connection if open.
  void dispose() {
    _db?.close();
    _db = null;
  }

  @override
  Future<Result<List<RecentDocumentEntry>>> listRecentDocuments({
    int limit = 25,
  }) async {
    final db = await _openDb();
    if (db != null) {
      try {
        final rows = db.select(
          '''
          SELECT id, title, kind, path, last_opened_at, page_count, thumbnail_path
          FROM recent_documents
          ORDER BY last_opened_at DESC
          LIMIT ?
          ''',
          [limit],
        );
        final entries = rows.map((row) {
          final kindName = row['kind'] as String? ?? 'customNotebook';
          return RecentDocumentEntry(
            id: row['id'] as String,
            title: row['title'] as String,
            kind: DocumentKind.values.firstWhere(
              (k) => k.name == kindName,
              orElse: () => DocumentKind.customNotebook,
            ),
            path: row['path'] as String,
            lastOpenedAt:
                DateTime.tryParse(row['last_opened_at'] as String? ?? '') ??
                DateTime.now().toUtc(),
            pageCount: (row['page_count'] as int?) ?? 1,
            thumbnailPath: row['thumbnail_path'] as String?,
          );
        }).toList();
        return Success<List<RecentDocumentEntry>>(entries);
      } on Object catch (e, st) {
        return Failure<List<RecentDocumentEntry>>(
          FileSystemError(
            message: 'Failed reading local recents database.',
            recoverySuggestion: 'Try restarting InkDesk.',
            cause: e,
          ),
          stackTrace: st,
        );
      }
    }
    return _listRecentsJson(limit: limit);
  }

  @override
  Future<Result<void>> upsertRecentDocument(RecentDocumentEntry entry) async {
    final db = await _openDb();
    if (db != null) {
      try {
        db
          ..execute(
            '''
            DELETE FROM recent_documents WHERE path = ? AND id != ?
            ''',
            [entry.path, entry.id],
          )
          ..execute(
            '''
            INSERT INTO recent_documents (
              id, title, kind, path, last_opened_at, page_count, thumbnail_path
            ) VALUES (?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
              title = excluded.title,
              kind = excluded.kind,
              path = excluded.path,
              last_opened_at = excluded.last_opened_at,
              page_count = excluded.page_count,
              thumbnail_path = excluded.thumbnail_path
            ''',
            [
              entry.id,
              entry.title,
              entry.kind.name,
              entry.path,
              entry.lastOpenedAt.toUtc().toIso8601String(),
              entry.pageCount,
              entry.thumbnailPath,
            ],
          );
        return const Success<void>(null);
      } on Object catch (e, st) {
        return Failure<void>(
          FileSystemError(
            message: 'Failed updating local recents database.',
            recoverySuggestion: 'Check disk space in AppData.',
            cause: e,
          ),
          stackTrace: st,
        );
      }
    }
    final existing = (await _listRecentsJson(limit: 100)).valueOrNull ??
        const <RecentDocumentEntry>[];
    final next = <RecentDocumentEntry>[
      entry,
      ...existing.where((e) => e.id != entry.id && e.path != entry.path),
    ].take(25).toList();
    return _writeRecentsJson(next);
  }

  @override
  Future<Result<void>> removeRecentDocument(String documentId) async {
    final db = await _openDb();
    if (db != null) {
      try {
        db.execute(
          'DELETE FROM recent_documents WHERE id = ?',
          [documentId],
        );
        return const Success<void>(null);
      } on Object catch (e, st) {
        return Failure<void>(
          FileSystemError(
            message: 'Failed removing recent entry.',
            recoverySuggestion: 'Try again.',
            cause: e,
          ),
          stackTrace: st,
        );
      }
    }
    final existing = (await _listRecentsJson(limit: 100)).valueOrNull ??
        const <RecentDocumentEntry>[];
    return _writeRecentsJson(
      existing.where((e) => e.id != documentId).toList(),
    );
  }

  @override
  Future<String?> getFlag(String key) async {
    final db = await _openDb();
    if (db != null) {
      final rows = db.select(
        'SELECT value FROM app_flags WHERE key = ?',
        [key],
      );
      if (rows.isEmpty) {
        return null;
      }
      return rows.first['value'] as String?;
    }
    final map = await _readFlagsJson();
    return map[key];
  }

  @override
  Future<void> setFlag(String key, String value) async {
    final db = await _openDb();
    if (db != null) {
      db.execute(
        '''
        INSERT INTO app_flags (key, value) VALUES (?, ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value
        ''',
        [key, value],
      );
      return;
    }
    final map = await _readFlagsJson();
    map[key] = value;
    final support = await _fs.getAppSupportDirectory();
    if (support case Success<String>(:final value)) {
      await _fs.writeStringAtomically(
        p.join(value, _flagsJsonName),
        jsonEncode(map),
      );
    }
  }

  Future<Map<String, String>> _readFlagsJson() async {
    final support = await _fs.getAppSupportDirectory();
    if (support case Failure<String>()) {
      return <String, String>{};
    }
    final path = p.join((support as Success<String>).value, _flagsJsonName);
    if (!await _fs.fileExists(path)) {
      return <String, String>{};
    }
    final raw = await _fs.readString(path);
    if (raw case Success<String>(:final value)) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map<String, Object?>) {
          return decoded.map((k, v) => MapEntry(k, v?.toString() ?? ''));
        }
      } on FormatException {
        return <String, String>{};
      }
    }
    return <String, String>{};
  }

  Future<Result<List<RecentDocumentEntry>>> _listRecentsJson({
    required int limit,
  }) async {
    final supportResult = await _fs.getAppSupportDirectory();
    if (supportResult case Failure<String>(:final error, :final stackTrace)) {
      return Failure<List<RecentDocumentEntry>>(error, stackTrace: stackTrace);
    }
    final recentsPath = p.join(
      (supportResult as Success<String>).value,
      _recentsJsonName,
    );
    if (!await _fs.fileExists(recentsPath)) {
      return const Success<List<RecentDocumentEntry>>(<RecentDocumentEntry>[]);
    }
    final rawResult = await _fs.readString(recentsPath);
    if (rawResult case Failure<String>(:final error, :final stackTrace)) {
      return Failure<List<RecentDocumentEntry>>(error, stackTrace: stackTrace);
    }
    try {
      final decoded = jsonDecode((rawResult as Success<String>).value);
      if (decoded is! List<Object?>) {
        return const Success<List<RecentDocumentEntry>>(
          <RecentDocumentEntry>[],
        );
      }
      final entries = <RecentDocumentEntry>[];
      for (final item in decoded) {
        if (item is Map<String, Object?>) {
          final id = item['id'] as String?;
          final title = item['title'] as String?;
          final path = item['path'] as String?;
          if (id == null || title == null || path == null) {
            continue;
          }
          final kindName = item['kind'] as String?;
          final kind = DocumentKind.values.firstWhere(
            (k) => k.name == kindName,
            orElse: () => DocumentKind.customNotebook,
          );
          entries.add(
            RecentDocumentEntry(
              id: id,
              title: title,
              kind: kind,
              path: path,
              lastOpenedAt:
                  DateTime.tryParse(item['lastOpenedAt'] as String? ?? '') ??
                  DateTime.now().toUtc(),
              pageCount: (item['pageCount'] as num?)?.toInt() ?? 1,
              thumbnailPath: item['thumbnailPath'] as String?,
            ),
          );
        }
      }
      entries.sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));
      return Success<List<RecentDocumentEntry>>(entries.take(limit).toList());
    } on FormatException {
      return const Success<List<RecentDocumentEntry>>(<RecentDocumentEntry>[]);
    }
  }

  Future<Result<void>> _writeRecentsJson(
    List<RecentDocumentEntry> entries,
  ) async {
    final supportResult = await _fs.getAppSupportDirectory();
    if (supportResult case Failure<String>(:final error, :final stackTrace)) {
      return Failure<void>(error, stackTrace: stackTrace);
    }
    final recentsPath = p.join(
      (supportResult as Success<String>).value,
      _recentsJsonName,
    );
    final encoded = const JsonEncoder.withIndent('  ').convert(
      entries
          .map(
            (e) => <String, Object?>{
              'id': e.id,
              'title': e.title,
              'kind': e.kind.name,
              'path': e.path,
              'lastOpenedAt': e.lastOpenedAt.toUtc().toIso8601String(),
              'pageCount': e.pageCount,
              'thumbnailPath': e.thumbnailPath,
            },
          )
          .toList(),
    );
    return _fs.writeStringAtomically(recentsPath, encoded);
  }
}
