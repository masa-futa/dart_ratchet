import 'dart:convert';

import '../version.dart';
import 'dependency_growth.dart';
import 'json.dart';
import 'measurement.dart';
import 'metric_descriptor.dart';

enum FindingStatus {
  newViolation('new'),
  worsened('worsened'),
  existing('existing');

  const FindingStatus(this.id);

  final String id;
}

/// A violation of the threshold or the reference.
final class Finding {
  const Finding({
    required this.measurement,
    required this.severity,
    required this.status,
    this.threshold,
    this.baseline,
  });

  final Measurement measurement;
  final Severity severity;
  final FindingStatus status;
  final int? threshold;

  /// The reference value used for the decision.
  final int? baseline;

  bool get isExisting => status == FindingStatus.existing;
}

/// The settings of a metric for this run.
final class MetricInfo {
  const MetricInfo({
    required this.id,
    required this.label,
    required this.kind,
    required this.enabled,
    required this.severity,
    this.threshold,
  });

  final String id;
  final String label;
  final MetricKind kind;
  final bool enabled;
  final Severity severity;
  final int? threshold;
}

/// One `// quality:ignore` comment.
final class Suppression {
  const Suppression({
    required this.file,
    required this.line,
    required this.metrics,
    required this.reason,
  });

  final String file;
  final int line;
  final List<String> metrics;
  final String reason;
}

/// The result of `check`. doc/json-schema.md describes the JSON.
final class Report {
  const Report({
    required this.files,
    required this.excludedFiles,
    required this.suppressed,
    required this.improved,
    required this.metrics,
    required this.suppressions,
    required this.findings,
    required this.measurements,
    this.dependencies,
    this.isGrowthJudged = false,
    this.toolVersion = packageVersion,
  });

  factory Report.parse(String source, {required String name}) => readJson(
    source,
    name: name,
    schemaVersion: schemaVersion,
    read: Report._fromJson,
  );

  factory Report._fromJson(Map<String, Object?> json) {
    final summary = json['summary']! as Map<String, Object?>;
    return Report(
      toolVersion:
          (json['tool']! as Map<String, Object?>)['version']! as String,
      files: summary['files']! as int,
      excludedFiles: summary['excludedFiles']! as int,
      suppressed: summary['suppressed']! as int,
      improved: summary['improved']! as int,
      metrics: [
        for (final m in jsonMaps(json['metrics']))
          MetricInfo(
            id: m['id']! as String,
            label: m['label']! as String,
            kind: MetricKind.values.byName(m['kind']! as String),
            enabled: m['enabled']! as bool,
            severity: Severity.values.byName(m['severity']! as String),
            threshold: m['threshold'] as int?,
          ),
      ],
      suppressions: [
        for (final s in jsonMaps(json['suppressions']))
          Suppression(
            file: s['file']! as String,
            line: s['line']! as int,
            metrics: jsonList<String>(s['metrics']),
            reason: s['reason']! as String,
          ),
      ],
      findings: [
        for (final f in jsonMaps(json['findings']))
          Finding(
            measurement: _measurementFromJson(f),
            severity: Severity.values.byName(f['severity']! as String),
            status: FindingStatus.values.firstWhere(
              (s) => s.id == f['status'],
              orElse: () => throw ArgumentError.value(f['status']),
            ),
            threshold: f['threshold'] as int?,
            baseline: f['baseline'] as int?,
          ),
      ],
      measurements: [
        for (final m in jsonMaps(json['measurements'])) _measurementFromJson(m),
      ],
      dependencies: switch (json['dependencies']) {
        final Map<String, Object?> dependencies => {
          for (final MapEntry(:key, :value)
              in (dependencies['files']! as Map<String, Object?>).entries)
            key: jsonList<String>(value),
        },
        _ => null,
      },
      isGrowthJudged: switch (json['dependencies']) {
        final Map<String, Object?> dependencies =>
          dependencies['compared']! as bool,
        _ => false,
      },
    );
  }

  static const schemaVersion = 1;

  final String toolVersion;
  final int files;
  final int excludedFiles;
  final int suppressed;

  /// Number of entries that are better than the baseline file. 0 without one.
  final int improved;
  final List<MetricInfo> metrics;
  final List<Suppression> suppressions;
  final List<Finding> findings;
  final List<Measurement> measurements;

  /// The files each file uses. Null unless `circular-dependency` is enabled.
  final Dependencies? dependencies;

  /// Whether [dependencies] were compared with those of the base commit.
  final bool isGrowthJudged;

  /// Whether `circular-dependency` is enabled but had nothing to compare with.
  bool get isGrowthUnjudged => dependencies != null && !isGrowthJudged;

  int get errors => _count(Severity.error);
  int get warnings => _count(Severity.warning);
  int get existing => findings.where((f) => f.isExisting).length;
  bool get passed => errors == 0;

  int _count(Severity severity) =>
      findings.where((f) => !f.isExisting && f.severity == severity).length;

  /// JSON with a trailing newline.
  String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(_toJson())}\n';

  Map<String, Object?> _toJson() => {
    'schemaVersion': schemaVersion,
    'tool': {'name': 'dart_ratchet', 'version': toolVersion},
    'summary': {
      'passed': passed,
      'errors': errors,
      'warnings': warnings,
      'existing': existing,
      'improved': improved,
      'files': files,
      'excludedFiles': excludedFiles,
      'suppressed': suppressed,
    },
    'metrics': [
      for (final m in metrics)
        {
          'id': m.id,
          'label': m.label,
          'kind': m.kind.name,
          'enabled': m.enabled,
          'threshold': m.threshold,
          'severity': m.severity.name,
        },
    ],
    'suppressions': [
      for (final s in suppressions)
        {
          'file': s.file,
          'line': s.line,
          'metrics': s.metrics,
          'reason': s.reason,
        },
    ],
    'findings': [
      for (final f in findings)
        {
          ..._measurementToJson(f.measurement),
          'threshold': f.threshold,
          'baseline': f.baseline,
          'severity': f.severity.name,
          'status': f.status.id,
        },
    ],
    'measurements': [for (final m in measurements) _measurementToJson(m)],
    if (dependencies case final files?)
      'dependencies': {'compared': isGrowthJudged, 'files': files},
  };
}

Map<String, Object?> _measurementToJson(Measurement m) => {
  'metric': m.metric,
  'file': m.file,
  'symbol': m.symbol,
  'line': m.line,
  'value': m.value,
  'before': m.before,
  'occurrences': m.occurrences,
  'details': m.details,
};

Measurement _measurementFromJson(Map<String, Object?> json) => Measurement(
  metric: json['metric']! as String,
  file: json['file']! as String,
  symbol: json['symbol']! as String,
  line: json['line']! as int,
  value: json['value']! as int,
  before: json['before'] as int?,
  occurrences: jsonList<int>(json['occurrences']),
  details: jsonList<String>(json['details']),
);
