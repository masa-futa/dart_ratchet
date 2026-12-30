import '../model/measurement.dart';
import '../model/report.dart';

/// Values to compare against: either the reference for the decision, or the
/// "Before" values.
final class Reference {
  const Reference({required this.metrics, required this.values});

  Reference.fromReport(Report report)
    : metrics = {
        for (final m in report.metrics)
          if (m.enabled) m.id,
      },
      values = {for (final m in report.measurements) m.key: m.value};

  /// Metrics that were enabled when the values were recorded. Any other metric
  /// counts as having no reference.
  final Set<String> metrics;
  final Map<MeasurementKey, int> values;

  int? operator [](MeasurementKey key) => values[key];
}
