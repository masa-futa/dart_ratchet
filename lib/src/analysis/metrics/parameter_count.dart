import '../../model/measurement.dart';
import '../../model/metric_descriptor.dart';
import '../metric.dart';
import '../source_file.dart';

/// 引数の数。
final class ParameterCount implements Metric {
  const ParameterCount();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'parameter-count',
    label: '引数の数',
    kind: MetricKind.threshold,
    severity: Severity.warning,
    threshold: 5,
  );

  @override
  Iterable<Measurement> measure(
    SourceFile file,
    Map<String, List<String>> options,
  ) sync* {
    for (final unit in file.functions) {
      final parameters = unit.parameters;
      if (parameters == null) continue;
      yield Measurement(
        metric: descriptor.id,
        file: file.path,
        symbol: unit.symbol,
        line: unit.line,
        startLine: unit.startLine,
        value: parameters.parameters.length,
      );
    }
  }
}
