import 'package:activity_learning_tracker/core/errors/domain_errors.dart';

/// Shared storage lifecycle state across canonical domain entities.
enum RecordLifecycleState { active, archived, deleted }

/// Immutable lifecycle, audit, and optimistic concurrency metadata.
final class LifecycleMetadata {
  const LifecycleMetadata({
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.archivedAtUtc,
    this.deletedAtUtc,
    this.version = 1,
  });

  factory LifecycleMetadata.created(DateTime nowUtc) {
    final utc = nowUtc.toUtc();
    return LifecycleMetadata(createdAtUtc: utc, updatedAtUtc: utc, version: 1);
  }

  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;
  final DateTime? archivedAtUtc;
  final DateTime? deletedAtUtc;
  final int version;

  RecordLifecycleState get state {
    if (deletedAtUtc != null) return RecordLifecycleState.deleted;
    if (archivedAtUtc != null) return RecordLifecycleState.archived;
    return RecordLifecycleState.active;
  }

  LifecycleMetadata touch(DateTime nowUtc) {
    return LifecycleMetadata(
      createdAtUtc: createdAtUtc,
      updatedAtUtc: nowUtc.toUtc(),
      archivedAtUtc: archivedAtUtc,
      deletedAtUtc: deletedAtUtc,
      version: version + 1,
    );
  }

  LifecycleMetadata archive(DateTime nowUtc) {
    if (deletedAtUtc != null) {
      throw const InvalidStateTransitionException(
        'Cannot archive a deleted record; restore it first.',
      );
    }
    final utc = nowUtc.toUtc();
    return LifecycleMetadata(
      createdAtUtc: createdAtUtc,
      updatedAtUtc: utc,
      archivedAtUtc: utc,
      deletedAtUtc: null,
      version: version + 1,
    );
  }

  LifecycleMetadata softDelete(DateTime nowUtc) {
    final utc = nowUtc.toUtc();
    return LifecycleMetadata(
      createdAtUtc: createdAtUtc,
      updatedAtUtc: utc,
      archivedAtUtc: archivedAtUtc,
      deletedAtUtc: utc,
      version: version + 1,
    );
  }

  LifecycleMetadata restore(DateTime nowUtc) {
    final utc = nowUtc.toUtc();
    return LifecycleMetadata(
      createdAtUtc: createdAtUtc,
      updatedAtUtc: utc,
      archivedAtUtc: null,
      deletedAtUtc: null,
      version: version + 1,
    );
  }
}
