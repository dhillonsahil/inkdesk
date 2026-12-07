import 'package:flutter/foundation.dart';

/// Functional result type for operations that can fail predictably without
/// throwing uncaught exceptions across architectural boundaries.
@immutable
sealed class Result<T> {
  /// Creates a [Result].
  const Result();

  /// Returns `true` when this result holds a [Success] value.
  bool get isSuccess => this is Success<T>;

  /// Returns `true` when this result holds a [Failure] error.
  bool get isFailure => this is Failure<T>;

  /// Returns the wrapped value if [Success], or `null` if [Failure].
  T? get valueOrNull => switch (this) {
        Success<T>(:final value) => value,
        Failure<T>() => null,
      };

  /// Pattern-matches on [Success] and [Failure].
  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(Object error, StackTrace? stackTrace) onFailure,
  }) {
    return switch (this) {
      Success<T>(:final value) => onSuccess(value),
      Failure<T>(:final error, :final stackTrace) =>
        onFailure(error, stackTrace),
    };
  }

  /// Transforms a [Success] value while preserving any [Failure].
  Result<R> map<R>(R Function(T value) transform) {
    return switch (this) {
      Success<T>(:final value) => Success<R>(transform(value)),
      Failure<T>(:final error, :final stackTrace) =>
        Failure<R>(error, stackTrace: stackTrace),
    };
  }
}

/// Represents a successful operation producing [value].
final class Success<T> extends Result<T> {
  /// Creates a [Success] holding [value].
  const Success(this.value);

  /// The successful value.
  final T value;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Success<T> && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

/// Represents a failed operation carrying [error] and optional [stackTrace].
final class Failure<T> extends Result<T> {
  /// Creates a [Failure] with [error] and optional [stackTrace].
  const Failure(this.error, {this.stackTrace});

  /// The domain error or exception object.
  final Object error;

  /// Optional stack trace captured at the failure site.
  final StackTrace? stackTrace;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Failure<T> && other.error == error;

  @override
  int get hashCode => error.hashCode;
}
