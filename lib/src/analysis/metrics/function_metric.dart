import '../../model/measurement.dart';
import '../function_unit.dart';
import '../metric.dart';
import '../source_file.dart';

/// A metric with one value per function.
abstract base class FunctionMetric implements Metric {
  const FunctionMetric();

  /// Null if the function is not measured.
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
