// lib/screens/pos/result.dart
sealed class Result<T, E> {
  const Result();

  factory Result.success(T value) = Success<T, E>;
  factory Result.failure(E error) = Failure<T, E>;

  bool get isSuccess => this is Success<T, E>;
  bool get isFailure => this is Failure<T, E>;

  T get successOrThrow {
    if (this is Success<T, E>) {
      return (this as Success<T, E>).value;
    }
    throw Exception('Cannot get value from a failure Result');
  }

  E get failureOrThrow {
    if (this is Failure<T, E>) {
      return (this as Failure<T, E>).error;
    }
    throw Exception('Cannot get error from a success Result');
  }

  Result<R, E> map<R>(R Function(T) fn) {
    if (this is Success<T, E>) {
      return Result.success(fn((this as Success<T, E>).value));
    } else {
      return Result.failure((this as Failure<T, E>).error);
    }
  }

  Result<T, F> mapError<F>(F Function(E) fn) {
    if (this is Success<T, E>) {
      return Result.success((this as Success<T, E>).value);
    } else {
      return Result.failure(fn((this as Failure<T, E>).error));
    }
  }

  void when({
    required Function(T) success,
    required Function(E) failure,
  }) {
    if (this is Success<T, E>) {
      success((this as Success<T, E>).value);
    } else {
      failure((this as Failure<T, E>).error);
    }
  }
}

class Success<T, E> extends Result<T, E> {
  final T value;
  const Success(this.value);
}

class Failure<T, E> extends Result<T, E> {
  final E error;
  const Failure(this.error);
}
