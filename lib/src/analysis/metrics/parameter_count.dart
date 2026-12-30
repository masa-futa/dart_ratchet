import '../../model/metric_descriptor.dart';
import '../function_unit.dart';
import '../source_file.dart';
import 'function_metric.dart';

/// Number of parameters.
final class ParameterCount extends FunctionMetric {
  const ParameterCount();

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: 'parameter-count',
    label: 'Parameter count',
    kind: MetricKind.threshold,
    severity: Severity.warning,
    threshold: 5,
  );

  @override
  int? valueOf(FunctionUnit unit, SourceFile file) =>
      unit.parameters?.parameters.length;
}
