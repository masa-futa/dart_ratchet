/// Identifies a measurement without its line number.
typedef MeasurementKey = (String metric, String file, String symbol);

/// The value of one metric at one place.
final class Measurement {
  const Measurement({
    required this.metric,
    required this.file,
    required this.line,
    required this.value,
    this.symbol = '',
    this.before,
    this.occurrences = const [],
    this.details = const [],
    int? startLine,
  }) : startLine = startLine ?? line;

  final String metric;

  /// Path relative to the root, separated by `/`.
  final String file;

  /// Name of the declaration. Empty for per-file metrics.
  final String symbol;

  /// Line of the declaration's name.
  final int line;

  /// First line of the declaration, including annotations. Used to match
  /// suppression comments and never written out.
  final int startLine;

  final int value;

  /// The value at the base commit.
  final int? before;

  /// Lines of the occurrences, for per-file metrics.
  final List<int> occurrences;

  /// Why the value is what it is.
  final List<String> details;

  MeasurementKey get key => (metric, file, symbol);

  Measurement withBefore(int? before) => _copy(before: before);

  /// The measurement without the occurrences on [lines]. [line] becomes the
  /// first one left.
  Measurement withoutOccurrences(Set<int> lines) {
    final rest = [
      for (final line in occurrences)
        if (!lines.contains(line)) line,
    ];
    return _copy(
      occurrences: rest,
      value: rest.length,
      line: rest.firstOrNull,
      before: before,
    );
  }

  Measurement _copy({
    int? before,
    List<int>? occurrences,
    int? value,
    int? line,
  }) => Measurement(
    metric: metric,
    file: file,
    symbol: symbol,
    line: line ?? this.line,
    startLine: line ?? startLine,
    value: value ?? this.value,
    before: before,
    occurrences: occurrences ?? this.occurrences,
    details: details,
  );

  /// Output order: file, line, symbol, metric.
  static int compare(Measurement a, Measurement b) {
    for (final order in [
      a.file.compareTo(b.file),
      a.line.compareTo(b.line),
      a.symbol.compareTo(b.symbol),
      a.metric.compareTo(b.metric),
    ]) {
      if (order != 0) return order;
    }
    return 0;
  }
}
