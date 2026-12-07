import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/annotations/rendering/page_image_layer.dart';
import 'package:inkdesk/core/utils/id_generator.dart';
import 'package:inkdesk/core/utils/logger.dart';
import 'package:inkdesk/documents/repositories/document_repository.dart';
import 'package:inkdesk/documents/repositories/local_document_repository.dart';
import 'package:inkdesk/ink/input/stylet_stylus_adapter.dart';
import 'package:inkdesk/ink/input/stylus_input_adapter.dart';
import 'package:inkdesk/pdf/export/pdf_export_service.dart';
import 'package:inkdesk/pdf/services/pdf_render_service.dart';
import 'package:inkdesk/pdf/services/pdfrx_render_service.dart';
import 'package:inkdesk/platform/platform_info.dart';
import 'package:inkdesk/settings/repositories/settings_repository.dart';
import 'package:inkdesk/settings/shortcut_registry.dart';
import 'package:inkdesk/storage/file_picker_service.dart';
import 'package:inkdesk/storage/file_system_service.dart';
import 'package:inkdesk/storage/local_metadata_store.dart';
import 'package:inkdesk/storage/local_project_store.dart';
import 'package:inkdesk/storage/project_store.dart';

/// Local-only diagnostic logger provider.
final appLoggerProvider = Provider<AppLogger>((ref) {
  return ConsoleAppLogger();
});

/// UUID generator provider.
final idGeneratorProvider = Provider<IdGenerator>((ref) {
  return const UuidIdGenerator();
});

/// Platform-safe filesystem service provider.
final fileSystemServiceProvider = Provider<FileSystemService>((ref) {
  return const LocalFileSystemService();
});

/// Native file/directory picker service provider (overridable in tests).
final filePickerServiceProvider = Provider<FilePickerService>((ref) {
  return const NativeFilePickerService();
});

/// Staged in-memory local image assets synced into `.inkdesk/assets/` on save.
final stagedImageAssetsProvider = Provider<StagedImageAssets>((ref) {
  return StagedImageAssets();
});

/// Folder-based `.inkdesk` project store provider.
final projectStoreProvider = Provider<ProjectStore>((ref) {
  return LocalProjectStore(
    ref.watch(fileSystemServiceProvider),
    stagedAssets: ref.watch(stagedImageAssetsProvider),
  );
});

/// PDFium-backed PDF rendering service provider (overridable in tests).
final pdfRenderServiceProvider = Provider<PdfRenderService>((ref) {
  final service = PdfrxRenderService(
    idGenerator: ref.watch(idGeneratorProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Flattened PDF and PNG export service provider.
final exportServiceProvider = Provider<ExportService>((ref) {
  return InkDeskExportService(
    pdfRenderService: ref.watch(pdfRenderServiceProvider),
    stagedAssets: ref.watch(stagedImageAssetsProvider),
  );
});

/// Local SQLite (with JSON fallback) metadata and recents store provider.
final localMetadataStoreProvider = Provider<LocalMetadataStore>((ref) {
  final store = SqliteMetadataStore(
    fileSystem: ref.watch(fileSystemServiceProvider),
  );
  ref.onDispose(store.dispose);
  return store;
});

/// Local-first document repository provider.
final documentRepositoryProvider = Provider<DocumentRepository>((ref) {
  return LocalDocumentRepository(
    projectStore: ref.watch(projectStoreProvider),
    fileSystem: ref.watch(fileSystemServiceProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    pdfRenderService: ref.watch(pdfRenderServiceProvider),
    metadataStore: ref.watch(localMetadataStoreProvider),
  );
});

/// Settings repository provider (overridable in tests).
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return const SharedPreferencesSettingsRepository();
});

/// Stylus input adapter provider using `stylet` enhancement with automatic
/// fallback to Flutter's PointerEvent pipeline.
final stylusInputAdapterProvider = Provider<StylusInputAdapter>((ref) {
  return StyletStylusInputAdapter();
});

/// Application-scoped command & shortcut registry provider.
final commandRegistryProvider = Provider<CommandRegistry>((ref) {
  return CommandRegistry();
});

/// Desktop OS capability & modifier descriptor provider.
final desktopPlatformInfoProvider = Provider<DesktopPlatformInfo>((ref) {
  return DesktopPlatformInfo.detect();
});
