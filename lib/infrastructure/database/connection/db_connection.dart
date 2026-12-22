import 'package:drift/drift.dart';

/// Diagnostic summary produced when opening native or browser persistence.
final class DatabaseConnectionResult {
  const DatabaseConnectionResult({
    required this.executor,
    required this.backendName,
    required this.isDurable,
    required this.encryptionActive,
    this.readCipherName,
    this.missingFeatures = const [],
  });

  final QueryExecutor executor;
  final String backendName;
  final bool isDurable;
  final bool encryptionActive;
  final String? Function()? readCipherName;
  final List<String> missingFeatures;
}
