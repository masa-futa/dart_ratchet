/// A mistake in the config or in how the tool was run. Ends with exit code 2.
final class RatchetException implements Exception {
  const RatchetException(this.message);

  final String message;

  @override
  String toString() => message;
}
