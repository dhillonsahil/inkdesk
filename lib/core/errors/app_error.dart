/// Base sealed error hierarchy for human-readable, recoverable application errors.
sealed class AppError implements Exception {
  /// Creates an [AppError].
  const AppError({
    required this.message,
    required this.recoverySuggestion,
    this.technicalDetails,
    this.cause,
  });

  /// Human-readable description suitable for display in banners or dialogs.
  final String message;

  /// Actionable suggestion explaining how the user can recover.
  final String recoverySuggestion;

  /// Optional technical diagnostics (shown only in debug builds or logs).
  final String? technicalDetails;

  /// Optional underlying exception.
  final Object? cause;

  @override
  String toString() => 'AppError: $message ($recoverySuggestion)';
}

/// Errors arising from local filesystem access (missing files, permissions, disk full).
final class FileSystemError extends AppError {
  /// Creates a [FileSystemError].
  const FileSystemError({
    required super.message,
    required super.recoverySuggestion,
    this.path,
    super.technicalDetails,
    super.cause,
  });

  /// Path involved in the failed operation, if available.
  final String? path;
}

/// Errors arising when opening, decrypting, or rendering a PDF document.
final class PdfLoadError extends AppError {
  /// Creates a [PdfLoadError].
  const PdfLoadError({
    required super.message,
    required super.recoverySuggestion,
    this.isPasswordProtected = false,
    this.isCorrupt = false,
    super.technicalDetails,
    super.cause,
  });

  /// True when the PDF requires a password before rendering.
  final bool isPasswordProtected;

  /// True when the PDF appears malformed or unreadable by PDFium.
  final bool isCorrupt;
}

/// Errors arising when reading or migrating a `.inkdesk` project.
final class CorruptProjectError extends AppError {
  /// Creates a [CorruptProjectError].
  const CorruptProjectError({
    required super.message,
    required super.recoverySuggestion,
    this.foundSchemaVersion,
    super.technicalDetails,
    super.cause,
  });

  /// Detected schema version in the project manifest, if readable.
  final int? foundSchemaVersion;
}

/// Errors raised when an operation or format is unsupported on the current platform.
final class UnsupportedFeatureError extends AppError {
  /// Creates an [UnsupportedFeatureError].
  const UnsupportedFeatureError({
    required super.message,
    required super.recoverySuggestion,
    super.technicalDetails,
    super.cause,
  });
}

/// Errors raised during PDF or image export.
final class ExportError extends AppError {
  /// Creates an [ExportError].
  const ExportError({
    required super.message,
    required super.recoverySuggestion,
    this.wasCancelled = false,
    super.technicalDetails,
    super.cause,
  });

  /// True when the user explicitly cancelled the export job.
  final bool wasCancelled;
}

/// Errors raised by stylus or pointer hardware adapters.
final class InputDeviceError extends AppError {
  /// Creates an [InputDeviceError].
  const InputDeviceError({
    required super.message,
    required super.recoverySuggestion,
    super.technicalDetails,
    super.cause,
  });
}

/// Catch-all error for unexpected failures that were caught safely.
final class UnexpectedError extends AppError {
  /// Creates an [UnexpectedError].
  const UnexpectedError({
    required super.message,
    required super.recoverySuggestion,
    super.technicalDetails,
    super.cause,
  });
}
