enum ChangeOperation { insert, update, archive, softDelete, restore, purge }

/// Durable local change-journal entry enabling future optional sync without a server today.
final class ChangeJournalEntry {
  const ChangeJournalEntry({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.entityVersion,
    required this.changedAtUtc,
  });

  final String id;
  final String entityType;
  final String entityId;
  final ChangeOperation operation;
  final int entityVersion;
  final DateTime changedAtUtc;
}

/// Immutable audit event for sensitive lifecycle, correction, and recovery actions.
final class AuditEvent {
  const AuditEvent({
    required this.id,
    required this.eventType,
    required this.entityType,
    required this.entityId,
    required this.summary,
    required this.occurredAtUtc,
  });

  final String id;
  final String eventType;
  final String entityType;
  final String entityId;
  final String summary;
  final DateTime occurredAtUtc;
}
