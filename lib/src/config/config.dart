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
    : enabled = descriptor.enabledByDefault,
      severity = descriptor.severity,
      threshold = descriptor.threshold,
      options = descriptor.options;

  final MetricDescriptor descriptor;
  final bool enabled;
  final Severity severity;
  final int? threshold;
  final Map<String, List<String>> options;

  MetricSettings copyWith({
    bool? enabled,
    Severity? severity,
    int? threshold,
    Map<String, List<String>>? options,
  }) => MetricSettings(
    descriptor: descriptor,
    enabled: enabled ?? this.enabled,
    severity: severity ?? this.severity,
    threshold: threshold ?? this.threshold,
    options: options ?? this.options,
  );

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
  const Config({required this.metrics, this.exclude = const [], this.paths});

  /// `recommended` プリセット。
  Config.recommended(Iterable<MetricDescriptor> descriptors)
    : metrics = [for (final d in descriptors) MetricSettings.defaults(d)],
      paths = null,
      exclude = const ['**.g.dart', '**.freezed.dart'];

  /// 登録順の全指標。無効なものも含む。
  final List<MetricSettings> metrics;

  /// ルートからの相対パスに対する glob。
  final List<String> exclude;

  /// 計測する、ルートからの相対パス。null なら `lib` と `bin`。
  final List<String>? paths;

  /// 指標ごとに有効か無効かを決め直した設定。
  Config withEnabled(bool Function(MetricSettings) isEnabled) => Config(
    exclude: exclude,
    paths: paths,
    metrics: [for (final m in metrics) m.copyWith(enabled: isEnabled(m))],
  );
}
