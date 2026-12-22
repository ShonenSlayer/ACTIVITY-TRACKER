import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';
import 'package:drift/wasm.dart';

/// Opens a browser Drift database via Wasm/OPFS/IndexedDB and flags volatile fallback.
Future<DatabaseConnectionResult> openPlatformDatabase({
  required String databaseName,
  String? nativeDirectoryPath,
  String? hexKey256,
}) async {
  final result = await WasmDatabase.open(
    databaseName: databaseName,
    sqlite3Uri: Uri.parse('sqlite3.wasm'),
    driftWorkerUri: Uri.parse('drift_worker.js'),
  );

  final impl = result.chosenImplementation;
  return DatabaseConnectionResult(
    executor: result.resolvedExecutor,
    backendName: 'wasm:${impl.name}',
    isDurable: impl != WasmStorageImplementation.inMemory,
    encryptionActive: false,
    missingFeatures: result.missingFeatures.map((f) => f.name).toList(),
  );
}
