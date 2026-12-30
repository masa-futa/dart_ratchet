import 'dart:convert';

import '../version.dart';
import 'failure.dart';
import 'measurement.dart';
import 'metric_descriptor.dart';

enum FindingStatus {
  newViolation('new'),
  worsened('worsened'),
  existing('existing');

  const FindingStatus(this.id);

  final String id;
}

/// しきい値か基準に照らした違反。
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

  /// 判定に使った基準値。
  final int? baseline;

  bool get isExisting => status == FindingStatus.existing;
}

/// 実行したときの指標の設定。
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

/// `// quality:ignore` の1件。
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

/// `check` の結果。JSON の形式は docs/json-schema.md。
final class Report {
  const Report({
    required this.files,
    required this.excludedFiles,
    required this.suppressed,
    required this.metrics,
    required this.suppressions,
    required this.findings,
    required this.measurements,
    this.toolVersion = packageVersion,
  });

  factory Report.parse(String source, {required String name}) {
    try {
      return Report._fromJson(jsonDecode(source) as Map<String, Object?>);
    } on RatchetException catch (e) {
      throw RatchetException('$name: ${e.message}');
    } on FormatException catch (e) {
      throw RatchetException('$name: JSON として読めません(${e.message})');
    } on TypeError {
      // 型の違いはキャストの失敗として現れる。
      throw RatchetException('$name: dart_ratchet の JSON ではありません');
    } on ArgumentError {
      throw RatchetException('$name: 知らない値が含まれています');
    }
  }

  factory Report._fromJson(Map<String, Object?> json) {
    final version = json['schemaVersion'];
    if (version != schemaVersion) {
      throw RatchetException(
        'schemaVersion $version は読めません(対応: $schemaVersion)',
      );
    }
    final summary = json['summary']! as Map<String, Object?>;
    return Report(
      toolVersion:
          (json['tool']! as Map<String, Object?>)['version']! as String,
      files: summary['files']! as int,
      excludedFiles: summary['excludedFiles']! as int,
      suppressed: summary['suppressed']! as int,
      metrics: [
        for (final m in _maps(json['metrics']))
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
        for (final s in _maps(json['suppressions']))
          Suppression(
            file: s['file']! as String,
            line: s['line']! as int,
            metrics: _list<String>(s['metrics']),
            reason: s['reason']! as String,
          ),
      ],
      findings: [
        for (final f in _maps(json['findings']))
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
        for (final m in _maps(json['measurements'])) _measurementFromJson(m),
      ],
    );
  }

  static const schemaVersion = 1;

  final String toolVersion;
  final int files;
  final int excludedFiles;
  final int suppressed;
  final List<MetricInfo> metrics;
  final List<Suppression> suppressions;
  final List<Finding> findings;
  final List<Measurement> measurements;

  int get errors => _count(Severity.error);
  int get warnings => _count(Severity.warning);
  int get existing => findings.where((f) => f.isExisting).length;
  bool get passed => errors == 0;

  int _count(Severity severity) =>
      findings.where((f) => !f.isExisting && f.severity == severity).length;

  /// 末尾に改行を付けた JSON。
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
  occurrences: _list<int>(json['occurrences']),
  details: _list<String>(json['details']),
);

List<T> _list<T>(Object? json) => [
  for (final item in json! as List<Object?>) item as T,
];

List<Map<String, Object?>> _maps(Object? json) =>
    _list<Map<String, Object?>>(json);
