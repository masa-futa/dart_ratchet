import '../model/failure.dart';

/// One failure found by another tool.
final class Problem {
  const Problem({
    required this.title,
    required this.message,
    this.file = '',
    this.line,
  });

  /// The name of the diagnostic or of the test.
  final String title;

  final String message;

  /// Path relative to the root. Empty if unknown.
  final String file;

  final int? line;

  /// Output order. Needed because tests run in parallel and finish in a
  /// different order each time.
  static int compare(Problem a, Problem b) {
    for (final order in [
      a.file.compareTo(b.file),
      (a.line ?? 0).compareTo(b.line ?? 0),
      a.title.compareTo(b.title),
      a.message.compareTo(b.message),
    ]) {
      if (order != 0) return order;
    }
    return 0;
  }
}

/// Turns every failure caused by an unexpected format in [read] into a
/// [RatchetException].
T readFormat<T>(T Function() read) {
  try {
    return read();
  } on FormatException catch (e) {
    throw RatchetException('not valid JSON (${e.message})');
  } on TypeError {
    // A value of the wrong type shows up as a failed cast.
    throw const RatchetException('not in the expected format');
  } on UnsupportedError {
    // A URL that cannot be converted to a path, such as `file://host/x`.
    throw const RatchetException(
      'contains a URL that cannot be converted to a path',
    );
  } on ArgumentError {
    throw const RatchetException('contains an unknown value');
  }
}
