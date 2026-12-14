import 'dart:async';

import 'package:cocoon/cocoon.dart';
import 'package:flutter/foundation.dart';

import '../../domain/failures.dart';

/// Runs [body] and maps storage errors to [Failure]s.
///
/// [MissingIndexException], [TransactionMisuseError] and SQLite errors are
/// bugs, not user errors: they become [StorageFailure] and are logged
/// (without document contents).
Future<T> guardStorage<T>(String operation, Future<T> Function() body) async {
  try {
    return await body();
  } on Failure {
    rethrow;
  } catch (error, stack) {
    throw _toStorageFailure(operation, error, stack);
  }
}

/// Maps errors on a watch stream the same way as [guardStorage].
extension GuardStream<T> on Stream<T> {
  Stream<T> guarded(String operation) => transform(
    StreamTransformer<T, T>.fromHandlers(
      handleError: (error, stack, sink) => sink.addError(
        error is Failure ? error : _toStorageFailure(operation, error, stack),
        stack,
      ),
    ),
  );
}

StorageFailure _toStorageFailure(
  String operation,
  Object error,
  StackTrace stack,
) {
  // Error types only: never log document contents.
  debugPrint('Storage error in $operation: ${error.runtimeType}');
  if (error is MissingIndexException || error is TransactionMisuseError) {
    debugPrintStack(stackTrace: stack, label: error.toString());
  }
  return StorageFailure('$operation: ${error.runtimeType}');
}
