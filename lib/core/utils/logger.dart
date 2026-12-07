import 'package:flutter/foundation.dart';

/// Severity levels for local diagnostic logging.
enum LogLevel {
  /// Verbose developer trace.
  debug,

  /// High-level lifecycle information.
  info,

  /// Recoverable issue or degraded fallback.
  warning,

  /// Error affecting an operation.
  error,
}

/// Local-only diagnostic logger. Never transmits telemetry over the network.
abstract interface class AppLogger {
  /// Logs a message at [level] with optional [tag], [error], and [stackTrace].
  void log(
    LogLevel level,
    String message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  });

  /// Convenience debug log.
  void debug(String message, {String? tag}) =>
      log(LogLevel.debug, message, tag: tag);

  /// Convenience info log.
  void info(String message, {String? tag}) =>
      log(LogLevel.info, message, tag: tag);

  /// Convenience warning log.
  void warning(String message, {String? tag, Object? error}) =>
      log(LogLevel.warning, message, tag: tag, error: error);

  /// Convenience error log.
  void error(
    String message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) =>
      log(
        LogLevel.error,
        message,
        tag: tag,
        error: error,
        stackTrace: stackTrace,
      );
}

/// Default local logger writing only in debug mode or when explicitly enabled.
final class ConsoleAppLogger extends AppLogger {
  /// Creates a [ConsoleAppLogger].
  ConsoleAppLogger({this.diagnosticLoggingEnabled = false});

  /// Whether diagnostic output is enabled in non-debug builds.
  final bool diagnosticLoggingEnabled;

  final List<String> _recentEntries = <String>[];

  /// In-memory ring buffer of recent log lines for local diagnostics views.
  List<String> get recentEntries => List<String>.unmodifiable(_recentEntries);

  @override
  void log(
    LogLevel level,
    String message, {
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    final prefix = tag == null ? '[${level.name}]' : '[${level.name}][$tag]';
    final line = error == null ? '$prefix $message' : '$prefix $message :: $error';
    _recentEntries.add(line);
    if (_recentEntries.length > 500) {
      _recentEntries.removeAt(0);
    }
    if (kDebugMode || diagnosticLoggingEnabled) {
      debugPrint(line);
      if (stackTrace != null && level == LogLevel.error) {
        debugPrintStack(stackTrace: stackTrace, maxFrames: 8);
      }
    }
  }
}
