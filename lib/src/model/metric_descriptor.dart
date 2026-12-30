/// What counts as a violation.
enum MetricKind {
  /// Exceeding the threshold.
  threshold,

  /// Exceeding the reference.
  increase,
}

enum Severity { error, warning }

/// Name and defaults of a metric. Used to validate the config and in output.
final class MetricDescriptor {
  const MetricDescriptor({
    required this.id,
    required this.label,
    required this.kind,
    required this.severity,
    this.threshold,
    this.enabledByDefault = true,
    this.options = const {},
  });

  final String id;
  final String label;
  final MetricKind kind;
  final Severity severity;

  /// Only [MetricKind.threshold] metrics have one.
  final int? threshold;

  /// If false, measured only when the config sets it or `--only` selects it.
  final bool enabledByDefault;

  /// Names and defaults of settings specific to this metric. Every value is a
  /// list of strings.
  final Map<String, List<String>> options;
}
