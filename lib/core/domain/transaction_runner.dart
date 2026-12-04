/// Opaque Pure-Dart marker representing an active atomic database transaction.
///
/// Domain UseCases accept and forward [TransactionContext] to repository
/// methods without importing SQLite packages into `domain/`.
abstract interface class TransactionContext {}

/// Pure-Dart abstraction for running multi-step mutations atomically.
///
/// Any exception thrown inside [action] aborts and rolls back the entire unit
/// of work before rethrowing.
abstract interface class TransactionRunner {
  Future<T> runInTransaction<T>(
    Future<T> Function(TransactionContext tx) action,
  );
}
