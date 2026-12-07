import 'package:file_picker/file_picker.dart';
import 'package:inkdesk/core/constants/app_constants.dart';
import 'package:path/path.dart' as p;

/// Abstraction over native desktop file/directory dialogs so UI workflows are
/// testable without invoking OS modal windows during widget tests.
abstract interface class FilePickerService {
  /// Prompts the user to choose a target `.inkdesk` project directory path.
  Future<String?> pickSaveProjectPath({required String suggestedTitle});

  /// Prompts the user to pick an existing `.inkdesk` project directory.
  Future<String?> pickOpenProjectDirectory();

  /// Prompts the user to pick a local `.pdf` file.
  Future<String?> pickPdfFile();

  /// Prompts the user to choose a destination `.pdf` path for export.
  Future<String?> pickExportPdfPath({required String suggestedTitle});

  /// Prompts the user to choose an output directory for per-page PNG export.
  Future<String?> pickExportPngDirectory();

  /// Prompts the user to pick a local image (`png`, `jpg`, `jpeg`, `webp`, `gif`).
  Future<String?> pickImageFile();
}

/// Default implementation backed by `file_picker`.
final class NativeFilePickerService implements FilePickerService {
  /// Creates a [NativeFilePickerService].
  const NativeFilePickerService();

  @override
  Future<String?> pickSaveProjectPath({required String suggestedTitle}) async {
    final parentUri = await FilePicker.pickDirectory(
      dialogTitle: 'Select Folder to Save InkDesk Project',
    );
    if (parentUri == null) {
      return null;
    }
    final safeName = _sanitize(suggestedTitle, fallback: 'Untitled_Notebook');
    final folderName = safeName.endsWith(AppConstants.projectExtension)
        ? safeName
        : '$safeName${AppConstants.projectExtension}';
    return p.join(parentUri.toFilePath(), folderName);
  }

  @override
  Future<String?> pickOpenProjectDirectory() async {
    final uri = await FilePicker.pickDirectory(
      dialogTitle: 'Open InkDesk Project (.inkdesk)',
    );
    return uri?.toFilePath();
  }

  @override
  Future<String?> pickPdfFile() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Open PDF Document',
      type: FileType.custom,
      allowedExtensions: const <String>['pdf'],
    );
    if (files.isEmpty) {
      return null;
    }
    return files.first.path;
  }

  @override
  Future<String?> pickExportPdfPath({required String suggestedTitle}) async {
    final parentUri = await FilePicker.pickDirectory(
      dialogTitle: 'Select Destination Folder for Exported PDF',
    );
    if (parentUri == null) {
      return null;
    }
    final safeName = _sanitize(suggestedTitle, fallback: 'InkDesk_Export');
    final fileName = safeName.toLowerCase().endsWith('.pdf')
        ? safeName
        : '${safeName}_annotated.pdf';
    return p.join(parentUri.toFilePath(), fileName);
  }

  @override
  Future<String?> pickExportPngDirectory() async {
    final uri = await FilePicker.pickDirectory(
      dialogTitle: 'Select Folder for Exported PNG Pages',
    );
    return uri?.toFilePath();
  }

  @override
  Future<String?> pickImageFile() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Insert Local Image',
      type: FileType.custom,
      allowedExtensions: const <String>['png', 'jpg', 'jpeg', 'webp', 'gif'],
    );
    if (files.isEmpty) {
      return null;
    }
    return files.first.path;
  }

  static String _sanitize(String raw, {required String fallback}) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    return cleaned.isEmpty ? fallback : cleaned;
  }
}
