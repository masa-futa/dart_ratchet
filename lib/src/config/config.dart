import '../model/metric_descriptor.dart';
import '../model/report.dart';

/// 1つの指標の設定。
final class MetricSettings {
  const MetricSettings({
    required this.descriptor,
    required this.enabled,
    required this.severity,
    required this.threshold,
    required this.options,
  });

  MetricSettings.defaults(this.descriptor)
    : enabled = true,
      severity = descriptor.severity,
      threshold = descriptor.threshold,
      options = descriptor.options;

  final MetricDescriptor descriptor;
  final bool enabled;
  final Severity severity;
  final int? threshold;
  final Map<String, List<String>> options;

  MetricInfo get info => MetricInfo(
    id: descriptor.id,
    label: descriptor.label,
    kind: descriptor.kind,
    enabled: enabled,
    severity: severity,
    threshold: threshold,
  );
}

/// 実行の設定。
final class Config {
  const Config({required this.metrics, this.exclude = const []});

  /// `recommended` プリセット。
  Config.recommended(Iterable<MetricDescriptor> descriptors)
    : metrics = [for (final d in descriptors) MetricSettings.defaults(d)],
      exclude = const ['**.g.dart', '**.freezed.dart'];

  /// 登録順の全指標。無効なものも含む。
  final List<MetricSettings> metrics;

  /// ルートからの相対パスに対する glob。
  final List<String> exclude;
}
