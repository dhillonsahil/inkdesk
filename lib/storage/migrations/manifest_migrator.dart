import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:inkdesk/core/errors/app_error.dart';

/// Migrates parsed `.inkdesk` `manifest.json` maps across schema revisions
/// while failing safely when a file originates from a newer unsupported app
/// version.
abstract final class ManifestMigrator {
  /// Validates and normalizes [raw] to [AppConstants.projectSchemaVersion].
  ///
  /// Throws [CorruptProjectError] if the payload lacks valid structural fields
  /// or declares a schema newer than this build supports.
  static Map<String, Object?> migrateToLatest(Map<String, Object?> raw) {
    final schemaVersion = (raw['schemaVersion'] as num?)?.toInt();
    if (schemaVersion == null || schemaVersion < 1) {
      throw CorruptProjectError(
        message: 'Project manifest is missing a valid schemaVersion.',
        recoverySuggestion:
            'The .inkdesk project may be incomplete or damaged.',
        foundSchemaVersion: schemaVersion,
      );
    }

    if (schemaVersion > AppConstants.projectSchemaVersion) {
      throw CorruptProjectError(
        message:
            'This project uses newer schema v$schemaVersion (this InkDesk supports up to v${AppConstants.projectSchemaVersion}).',
        recoverySuggestion: 'Update InkDesk before opening this project.',
        foundSchemaVersion: schemaVersion,
      );
    }

    final normalized = Map<String, Object?>.from(raw)
      ..putIfAbsent('isInfiniteCanvas', () => false)
      ..putIfAbsent(
        'bookmarks',
        () => const <Map<String, Object?>>[],
      );
    normalized['schemaVersion'] = AppConstants.projectSchemaVersion;
    return normalized;
  }
}
