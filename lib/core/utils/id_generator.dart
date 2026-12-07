import 'package:uuid/uuid.dart';

/// Generates unique identifiers for documents, pages, strokes, and annotations.
// ignore: one_member_abstracts
abstract interface class IdGenerator {
  /// Generates a globally unique string identifier.
  String nextId();
}

/// RFC 4122 UUID v4 implementation of [IdGenerator].
final class UuidIdGenerator implements IdGenerator {
  /// Creates a [UuidIdGenerator].
  const UuidIdGenerator([this._uuid = const Uuid()]);

  final Uuid _uuid;

  @override
  String nextId() => _uuid.v4();
}
