/// Typed failures that cross the repository boundary.
sealed class Failure implements Exception {
  const Failure(this.message);

  /// Developer-facing detail. The UI shows [userMessage].
  final String message;

  String get userMessage;

  @override
  String toString() => '$runtimeType: $message';
}

final class NotFoundFailure extends Failure {
  const NotFoundFailure(super.message);

  @override
  String get userMessage => 'Could not find the $message.';
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message);

  @override
  String get userMessage => message;
}

final class StorageFailure extends Failure {
  const StorageFailure(super.message);

  @override
  String get userMessage => 'Something went wrong saving your data.';
}

final class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'network']);

  @override
  String get userMessage =>
      'Could not reach the server. Check your connection.';
}

/// An outside service (such as an AI provider) refused or failed the
/// request; [message] is already worded for the user.
final class ServiceFailure extends Failure {
  const ServiceFailure(super.message);

  @override
  String get userMessage => message;
}

/// A locked file needs a password, or the one given is wrong.
final class PasswordFailure extends Failure {
  const PasswordFailure({required this.wasTried})
    : super(wasTried ? 'wrong password' : 'password needed');

  /// A password was given and didn't open the file.
  final bool wasTried;

  @override
  String get userMessage => wasTried
      ? "That password didn't open the file."
      : 'This file needs a password.';
}

final class UnknownFailure extends Failure {
  const UnknownFailure(super.message);

  @override
  String get userMessage => 'Something went wrong.';
}

/// Wraps any error as a [Failure].
Failure toFailure(Object error) =>
    error is Failure ? error : UnknownFailure(error.toString());
