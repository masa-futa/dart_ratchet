/// 行番号を使わない照合キー。
typedef MeasurementKey = (String metric, String file, String symbol);

/// 1つの指標を1か所で測った値。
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

  /// ルートからの相対パス。区切りは `/`。
  final String file;

  /// 宣言の名前。ファイル単位の指標では空。
  final String symbol;

  /// 宣言の名前の行。
  final int line;

  /// 宣言の最初の行(アノテーションを含む)。除外コメントの照合に使い、出力しない。
  final int startLine;

  final int value;

  /// 分岐元での値。
  final int? before;

  /// ファイル単位の指標の出現行。
  final List<int> occurrences;

  /// 値の理由。
  final List<String> details;

  MeasurementKey get key => (metric, file, symbol);

  Measurement withBefore(int? before) => _copy(before: before);

  /// [lines] の出現を除いた計測値。[line] は残った最初の出現になる。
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

  /// 出力の並び。file、line、symbol、metric の順。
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
