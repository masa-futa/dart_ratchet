import '../model/metric_descriptor.dart';
import '../model/report.dart';

/// The settings of one metric.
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

/// The config for a run.
final class Config {
  const Config({required this.metrics, this.exclude = const [], this.paths});

  /// The `recommended` preset.
  Config.recommended(Iterable<MetricDescriptor> descriptors)
    : metrics = [for (final d in descriptors) MetricSettings.defaults(d)],
      paths = null,
      exclude = const ['**.g.dart', '**.freezed.dart'];

  /// Every metric in registration order, including disabled ones.
  final List<MetricSettings> metrics;

  /// Globs matched against paths relative to the root.
  final List<String> exclude;

  /// What to measure, relative to the root. Null means `lib` and `bin`.
  final List<String>? paths;

  /// A copy that decides anew, for each metric, whether it is enabled.
  Config withEnabled(bool Function(MetricSettings) isEnabled) => Config(
    exclude: exclude,
    paths: paths,
    metrics: [for (final m in metrics) m.copyWith(enabled: isEnabled(m))],
  );
}
