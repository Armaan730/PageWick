/// The outcome of an operation that can fail, such as opening a file.
///
/// Returning a [Result] instead of throwing makes the failure case part of the
/// type, so a screen can't forget to handle it:
///
/// ```dart
/// switch (await openDocument(path)) {
///   case Ok(:final value): showReader(value);
///   case Err(:final error): showError(error);
/// }
/// ```
sealed class Result<T> {
  const Result();
}

final class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

final class Err<T> extends Result<T> {
  const Err(this.error, [this.stackTrace]);
  final Object error;
  final StackTrace? stackTrace;
}
