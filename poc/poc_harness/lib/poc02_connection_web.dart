import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:drift/wasm.dart';
import 'package:poc_harness/poc02_connection.dart';

@JS('navigator')
external JSObject get _navigator;

Future<StorageOpenReport> openPlatformPocDatabase(String dbName) async {
  final result = await WasmDatabase.open(
    databaseName: dbName,
    sqlite3Uri: Uri.parse('sqlite3.wasm'),
    driftWorkerUri: Uri.parse('drift_worker.js'),
  );

  final impl = result.chosenImplementation;
  // inMemory is non-durable; app must NEVER silently accept it as persistent storage.
  final isDurable = impl != WasmStorageImplementation.inMemory;

  int? quotaBytes;
  int? usageBytes;
  bool? persistedGranted;
  try {
    final storage = _navigator.getProperty<JSObject?>('storage'.toJS);
    if (storage != null) {
      final estimatePromise = storage.callMethod<JSPromise<JSObject>>(
        'estimate'.toJS,
      );
      final estimate = await estimatePromise.toDart;
      final q = estimate.getProperty<JSNumber?>('quota'.toJS);
      final u = estimate.getProperty<JSNumber?>('usage'.toJS);
      quotaBytes = q?.toDartInt;
      usageBytes = u?.toDartInt;

      final persistedPromise = storage.callMethod<JSPromise<JSBoolean>>(
        'persisted'.toJS,
      );
      persistedGranted = (await persistedPromise.toDart).toDart;
    }
  } catch (_) {
    // StorageManager estimate/persisted unavailable in restricted browser contexts.
  }

  return StorageOpenReport(
    executor: result.resolvedExecutor,
    implementationName: impl.name,
    isDurable: isDurable,
    missingFeatures: result.missingFeatures.map((f) => f.name).toList(),
    quotaBytes: quotaBytes,
    usageBytes: usageBytes,
    persistedGranted: persistedGranted,
  );
}
