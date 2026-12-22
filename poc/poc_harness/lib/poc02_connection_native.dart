import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:poc_harness/poc01_native_executor.dart';
import 'package:poc_harness/poc02_connection.dart';

Future<StorageOpenReport> openPlatformPocDatabase(String dbName) async {
  final dir = await getApplicationDocumentsDirectory();
  final file = File(p.join(dir.path, '$dbName.sqlite'));
  return StorageOpenReport(
    executor: openNativeExecutor(file),
    implementationName: 'nativeSqliteWal (${file.path})',
    isDurable: true,
    missingFeatures: const [],
  );
}
