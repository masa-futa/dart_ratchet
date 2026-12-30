import '../model/metric_descriptor.dart';
import '../model/report.dart';
import 'plural.dart';
import 'printable.dart';

/// Shown so that a metric that is on does not seem to have passed.
const notJudged =
    'Not judged: circular-dependency (needs a base report with the metric on)';

/// Text for people to read.
String renderText(Report report) {
  final labels = {for (final m in report.metrics) m.id: m.label};
  final buffer = StringBuffer();
  for (final finding in report.findings.where((f) => !f.isExisting)) {
    final Finding(measurement: m, :threshold, :baseline) = finding;
    final mark = finding.severity == Severity.error ? 'error' : 'warning';
    final symbol = m.symbol.isEmpty ? '' : ' ${m.symbol}';
    final limit = threshold == null ? '' : ', limit $threshold';
    final base = baseline == null ? '' : ', reference $baseline';
    buffer.writeln(
      printable(
        '$mark ${m.file}:${m.line}$symbol: '
        '${labels[m.metric]} ${m.value}$limit$base [${m.metric}]',
      ),
    );
    for (final detail in m.details) {
      buffer.writeln('    ${printable(detail)}');
    }
  }
  if (buffer.isNotEmpty) buffer.writeln();

  final disabled = [
    for (final m in report.metrics)
      if (!m.enabled) m.id,
  ];
  buffer
    ..writeln(
      '${report.passed ? 'Passed' : 'Failed'}: '
      '${counted(report.errors, 'error')}, '
      '${counted(report.warnings, 'warning')}, '
      '${counted(report.existing, 'existing violation')}',
    )
    ..writeln(
      'Measured ${counted(report.files, 'file')} '
      '(${report.excludedFiles} excluded) / '
      'Disabled metrics: ${disabled.isEmpty ? 'none' : disabled.join(', ')} / '
      'Suppression comments: ${report.suppressions.length} '
      '(${counted(report.suppressed, 'measurement')} suppressed)',
    );
  if (report.isGrowthUnjudged) buffer.writeln('$notJudged.');
  if (report.improved > 0) {
    buffer.writeln(
      'Improved since the baseline: '
      '${counted(report.improved, 'entry', plural: 'entries')}. '
      'Run `dart_ratchet baseline` to update it.',
    );
  }
  return buffer.toString();
}
