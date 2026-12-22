import 'package:activity_learning_tracker/domain/repositories/repositories.dart';
import 'package:activity_learning_tracker/infrastructure/database/app_database.dart';

/// Executes application commands inside a single atomic Drift DB transaction.
final class DriftTransactionRunner implements TransactionRunner {
  const DriftTransactionRunner(this.db);

  final AppDatabase db;

  @override
  Future<T> runInTransaction<T>(Future<T> Function() action) {
    return db.transaction(action);
  }
}
