import '../../model/measurement.dart';
import '../../model/metric_descriptor.dart';
import '../metric.dart';
import '../source_file.dart';

/// Cycles that are new or larger than at the base commit.
///
/// Needs all files at once, so `check` compares them (cli/growth.dart) and
/// this only describes the metric.
final class CircularDependency implements Metric {
  const CircularDependency();

  static const id = 'circular-dependency';

  @override
  MetricDescriptor get descriptor => const MetricDescriptor(
    id: id,
    label: 'Files in a circular dependency',
    kind: MetricKind.increase,
    severity: Severity.warning,
    enabledByDefault: false,
  );

  @override
  Iterable<Measurement> measure(
    SourceFile file,
    Map<String, List<String>> options,
  ) => const [];
}
