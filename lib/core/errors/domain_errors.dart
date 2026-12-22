/// Base class for all domain and persistence-integrity exceptions.
sealed class DomainException implements Exception {
  const DomainException(this.message);

  /// Human-readable diagnostic description without sensitive user content.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Thrown when domain entity invariants or field constraints fail.
final class ValidationException extends DomainException {
  const ValidationException(super.message, {this.field});

  final String? field;
}

/// Thrown when adding a prerequisite, dependency, or parent link creates a cycle.
final class CycleDetectedException extends DomainException {
  const CycleDetectedException(super.message);
}

/// Thrown when a requested entity does not exist or is inaccessible.
final class NotFoundException extends DomainException {
  const NotFoundException(super.message);
}

/// Thrown when a state machine transition violates domain rules.
final class InvalidStateTransitionException extends DomainException {
  const InvalidStateTransitionException(super.message);
}

/// Thrown when an optimistic concurrency `version` check fails.
final class ConcurrencyConflictException extends DomainException {
  const ConcurrencyConflictException(super.message);
}

/// Thrown when starting a simultaneous active focus session is disallowed.
final class DuplicateActiveSessionException extends DomainException {
  const DuplicateActiveSessionException(super.message);
}

/// Thrown when attempting to aggregate incompatible measurement units.
final class IncompatibleUnitException extends DomainException {
  const IncompatibleUnitException(super.message);
}

/// Thrown when attachment or import metadata fails safety validation.
final class SecurityValidationException extends DomainException {
  const SecurityValidationException(super.message);
}

/// Thrown when database integrity, migration, or storage durability checks fail.
final class PersistenceFailureException extends DomainException {
  const PersistenceFailureException(super.message);
}
