import 'package:drift/drift.dart';

/// Diagnostic summary returned when opening the PoC database.
final class StorageOpenReport {
  const StorageOpenReport({
    required this.executor,
    required this.implementationName,
    required this.isDurable,
    required this.missingFeatures,
    this.quotaBytes,
    this.usageBytes,
    this.persistedGranted,
  });

  final QueryExecutor executor;
  final String implementationName;
  final bool isDurable;
  final List<String> missingFeatures;
  final int? quotaBytes;
  final int? usageBytes;
  final bool? persistedGranted;
}
