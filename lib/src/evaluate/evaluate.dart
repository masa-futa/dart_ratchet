import '../config/config.dart';
import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import '../model/report.dart';

/// 判定の基準、または「変更前」の値。
final class Reference {
  const Reference({required this.metrics, required this.values});

  /// 基準を作ったときに有効だった指標。ほかの指標は「基準がない」とみなす。
  final Set<String> metrics;
  final Map<MeasurementKey, int> values;

  int? operator [](MeasurementKey key) => values[key];
}

/// 計測値を設定と基準に照らして違反を返す。並びは [measurements] のまま。
List<Finding> evaluate({
  required Config config,
  required Iterable<Measurement> measurements,
  Reference? baseline,
}) {
  final settings = {for (final m in config.metrics) m.descriptor.id: m};
  final findings = <Finding>[];
  for (final measurement in measurements) {
    final metric = settings[measurement.metric]!;
    final hasBaseline = baseline?.metrics.contains(measurement.metric) ?? false;
    final base = hasBaseline ? baseline![measurement.key] : null;
    final status = switch (metric.descriptor.kind) {
      MetricKind.threshold => _byThreshold(
        measurement.value,
        metric.threshold!,
        base,
      ),
      MetricKind.increase =>
        hasBaseline ? _byIncrease(measurement.value, base ?? 0) : null,
    };
    if (status == null) continue;
    findings.add(
      Finding(
        measurement: measurement,
        severity: metric.severity,
        status: status,
        threshold: metric.threshold,
        baseline: base,
      ),
    );
  }
  return findings;
}

FindingStatus? _byThreshold(int value, int threshold, int? base) {
  if (value <= threshold) return null;
  if (base == null || base <= threshold) return FindingStatus.newViolation;
  return value > base ? FindingStatus.worsened : FindingStatus.existing;
}

FindingStatus? _byIncrease(int value, int base) {
  if (value <= base) return null;
  return base == 0 ? FindingStatus.newViolation : FindingStatus.worsened;
}
