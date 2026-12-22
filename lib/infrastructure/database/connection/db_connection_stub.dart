import 'package:activity_learning_tracker/infrastructure/database/connection/db_connection.dart';

Future<DatabaseConnectionResult> openPlatformDatabase({
  required String databaseName,
  String? nativeDirectoryPath,
  String? hexKey256,
}) {
  throw UnsupportedError('Platform database adapter is not available.');
}
