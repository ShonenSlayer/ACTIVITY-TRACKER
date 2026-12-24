import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/domain/entities/system_records.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart';

/// Shared repository helpers for lifecycle mapping, optimistic locking, and change logs.
abstract final class DriftRepositoryHelpers {
  static LifecycleMetadata lifecycleFromColumns({
    required int createdAtUtcMs,
    required int updatedAtUtcMs,
    required int? archivedAtUtcMs,
    required int? deletedAtUtcMs,
    required int version,
  }) {
    return LifecycleMetadata(
      createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
        createdAtUtcMs,
        isUtc: true,
      ),
      updatedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        updatedAtUtcMs,
        isUtc: true,
      ),
      archivedAtUtc: archivedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(archivedAtUtcMs, isUtc: true),
      deletedAtUtc: deletedAtUtcMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(deletedAtUtcMs, isUtc: true),
      version: version,
    );
  }

  /// Enforces optimistic concurrency: incoming version must exceed [existingVersion]
  /// when [requireVersionBump] is true, or be at least [existingVersion] otherwise.
  static void verifyOptimisticVersion({
    required int? existingVersion,
    required int incomingVersion,
    required String entityLabel,
    bool requireVersionBump = false,
  }) {
    if (existingVersion == null) return;
    if (incomingVersion < existingVersion ||
        (requireVersionBump && incomingVersion <= existingVersion)) {
      throw ConcurrencyConflictException(
        'Stale write rejected for $entityLabel: '
        'incoming version $incomingVersion conflicts with stored $existingVersion.',
      );
    }
  }

  static Future<void> appendChangeJournal({
    required AppDatabase db,
    required IdGenerator ids,
    required String entityType,
    required String entityId,
    required ChangeOperation operation,
    required int entityVersion,
    required DateTime changedAtUtc,
  }) {
    return db
        .into(db.changeJournalEntries)
        .insert(
          ChangeJournalEntriesCompanion.insert(
            id: ids.nextId(),
            entityType: entityType,
            entityId: entityId,
            operation: operation.name,
            entityVersion: entityVersion,
            changedAtUtcMs: changedAtUtc.toUtc().millisecondsSinceEpoch,
          ),
        );
  }

  static Future<void> appendAuditEvent({
    required AppDatabase db,
    required IdGenerator ids,
    required String eventType,
    required String entityType,
    required String entityId,
    required String summary,
    required DateTime occurredAtUtc,
  }) {
    return db
        .into(db.auditEvents)
        .insert(
          AuditEventsCompanion.insert(
            id: ids.nextId(),
            eventType: eventType,
            entityType: entityType,
            entityId: entityId,
            summary: summary,
            occurredAtUtcMs: occurredAtUtc.toUtc().millisecondsSinceEpoch,
          ),
        );
  }
}
