import '../../model/measurement.dart';
import '../function_unit.dart';
import '../metric.dart';
import '../source_file.dart';

/// 関数の単位ごとに1つの値を出す指標。
abstract base class FunctionMetric implements Metric {
  const FunctionMetric();

  /// 測らない単位では null。
  int? valueOf(FunctionUnit unit, SourceFile file);

  @override
  Iterable<Measurement> measure(
    SourceFile file,
    Map<String, List<String>> options,
  ) sync* {
    for (final unit in file.functions) {
      final value = valueOf(unit, file);
      if (value == null) continue;
      yield Measurement(
        metric: descriptor.id,
        file: file.path,
        symbol: unit.symbol,
        line: unit.line,
        startLine: unit.startLine,
        value: value,
      );
    }
  }
}
