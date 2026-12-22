import 'package:uuid/uuid.dart';

/// Generates globally unique, locally created entity identifiers.
abstract interface class IdGenerator {
  String nextId();
}

/// Default UUID v4 generator for offline-first records.
final class UuidV4Generator implements IdGenerator {
  const UuidV4Generator();

  static const Uuid _uuid = Uuid();

  @override
  String nextId() => _uuid.v4();
}
