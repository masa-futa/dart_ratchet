import '../model/measurement.dart';
import '../model/report.dart';

/// 比べる相手の値。判定の基準か、「変更前」。
final class Reference {
  const Reference({required this.metrics, required this.values});

  Reference.fromReport(Report report)
    : metrics = {
        for (final m in report.metrics)
          if (m.enabled) m.id,
      },
      values = {for (final m in report.measurements) m.key: m.value};

  /// 値を作ったときに有効だった指標。ほかの指標は「基準がない」とみなす。
  final Set<String> metrics;
  final Map<MeasurementKey, int> values;

  int? operator [](MeasurementKey key) => values[key];
}
