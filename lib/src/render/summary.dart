import '../external/analyze_output.dart';
import '../external/problem.dart';
import '../external/test_output.dart';
import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import '../model/report.dart';
import 'markdown.dart';
import 'plural.dart';
import 'printable.dart';
import 'text.dart' show notJudged;

/// Marks the comment so that later runs can find and update it. [id] tells
/// apart several summaries on the same PR.
///
/// The action builds the same marker in action/comment.sh.
String summaryMarker(String id) =>
    '<!-- dart_ratchet:summary${id.isEmpty ? '' : ' ${printable(id)}'} -->';

/// GitHub limits a comment to 65,536 characters.
const _maxLength = 60000;

const _maxItems = 20;

/// One check in the summary.
sealed class SummaryCheck {
  const SummaryCheck();

  String get name;
  bool get passed;
  String get detail;

  /// Details of the failures, as lines starting with a heading.
  List<String> get section;
}

/// A check whose results could not be read.
final class UnreadableCheck extends SummaryCheck {
  const UnreadableCheck(this.name);

  @override
  final String name;

  @override
  bool get passed => false;

  @override
  String get detail => 'Could not read the results';

  @override
  List<String> get section => const [];
}

final class AnalyzeCheck extends SummaryCheck {
  const AnalyzeCheck(this.result);

  static const checkName = 'dart analyze';

  final AnalyzeResult result;

  @override
  String get name => checkName;

  @override
  bool get passed => result.passed;

  @override
  String get detail => _counts([
    ('error', result.errors.length),
    ('warning', result.warnings.length),
    ('info', result.infos),
  ], none: 'No issues');

  @override
  List<String> get section => _list('Issues from dart analyze', [
    for (final p in result.errors) '- Error ${_problem(p)}',
    for (final p in result.warnings) '- Warning ${_problem(p)}',
  ]);
}

final class TestCheck extends SummaryCheck {
  const TestCheck(this.result);

  static const checkName = 'Tests';

  final TestResult result;

  @override
  String get name => checkName;

  @override
  bool get passed => result.passed;

  @override
  String get detail => _testDetail(result, [
    if (result.failures.isNotEmpty) '${result.failures.length} failed',
    '${result.succeeded} passed',
  ]);

  @override
  List<String> get section => _list('Failed tests', [
    for (final p in result.failures) '- ${_problem(p)}',
  ]);
}

/// Tests that enforce the dependency rules.
final class ArchTestCheck extends SummaryCheck {
  const ArchTestCheck(this.result);

  static const checkName = 'Dependency rules';

  final TestResult result;

  @override
  String get name => checkName;

  @override
  bool get passed => result.passed;

  @override
  String get detail => _testDetail(result, [
    result.failures.isEmpty
        ? 'No violations'
        : counted(result.failures.length, 'violation'),
  ]);

  @override
  List<String> get section => _list('Dependency rule violations', [
    for (final p in result.failures) '- ${_problem(p)}',
  ]);
}

final class MetricsCheck extends SummaryCheck {
  const MetricsCheck(this.report);

  static const checkName = 'Quality metrics';

  final Report report;

  @override
  String get name => checkName;

  @override
  bool get passed => report.passed;

  @override
  String get detail => _counts([
    ('regression', report.errors),
    ('warning', report.warnings),
  ], none: 'No regressions');

  @override
  List<String> get section => [..._blocking(), ..._recommended()];

  List<String> _blocking() {
    final findings = blockingFindings(report);
    if (findings.isEmpty) return const [];
    return [
      '',
      '### Must fix',
      '',
      '| Location | Metric | Before → After | Limit |',
      '| --- | --- | --- | --- |',
      for (final f in findings.take(_maxItems)) _row(f),
      ..._rest(findings.length),
      ..._reasons(findings),
    ];
  }

  String _row(Finding f) => [
    _place(f),
    _label(report, f),
    _change(f),
    [?f.threshold, ?_baseline(f)].join(', '),
  ].map((cell) => '| ${tableCell(cell)} ').followedBy(['|']).join();

  List<String> _recommended() {
    final findings = _active(report, Severity.warning);
    return [
      ..._list('Worth checking', [
        for (final f in findings) '- ${_place(f)}: ${_describe(report, f)}',
      ]),
      ..._reasons(findings),
    ];
  }

  List<String> _reasons(List<Finding> findings) {
    final reasons = [
      for (final f in findings.take(_maxItems))
        for (final detail in f.measurement.details)
          '- ${_place(f)}: ${code(detail)}',
    ];
    if (reasons.isEmpty) return const [];
    return [
      '',
      '<details><summary>Why these values</summary>',
      '',
      ...reasons.take(_maxItems),
      ..._rest(reasons.length),
      '',
      '</details>',
    ];
  }
}

/// The summary for the PR comment and the workflow run page.
String renderSummary(List<SummaryCheck> checks, {String id = ''}) {
  final report = checks.whereType<MetricsCheck>().firstOrNull?.report;
  return joinWithin(
    _maxLength,
    lines: [
      summaryMarker(id),
      '## ${_heading(checks, report?.errors ?? 0)}',
      if (id.isNotEmpty) ...['', 'Target: ${code(id)}'],
      '',
      '| Check | Result | Details |',
      '| --- | --- | --- |',
      for (final c in checks)
        '| ${c.name} | ${c.passed ? '✅' : '❌'} | ${c.detail} |',
      // The metrics come first so that readers see what to fix.
      for (final c in checks.whereType<MetricsCheck>()) ...c.section,
      for (final c in checks)
        if (c is! MetricsCheck) ...c.section,
    ],
    footer: report == null ? const [] : ['', _settings(report)],
  );
}

/// Comments for lines in the diff. Returns every cause of failure, and only
/// those.
///
/// `line` is null for per-file metrics, because we cannot tell which lines are
/// the added ones.
List<Map<String, Object?>> renderAnnotations(
  Report report, {
  String id = '',
}) => [
  for (final f in blockingFindings(report))
    {
      'path': f.measurement.file,
      'line': f.measurement.symbol.isEmpty ? null : f.measurement.line,
      'marker': _lineMarker(id, f.measurement),
      'body': [
        if (f.measurement.symbol.isEmpty)
          _describe(report, f)
        else
          '${code(f.measurement.symbol)}: ${_describe(report, f)}',
        if (f.measurement.details.isNotEmpty) '',
        for (final d in f.measurement.details.take(_maxItems)) '- ${code(d)}',
        ..._rest(f.measurement.details.length),
      ].join('\n'),
    },
];

/// Finds the same finding again after the next push. Leaves out the line number
/// because it changes.
String _lineMarker(String id, Measurement m) {
  final key = [
    if (id.isNotEmpty) id,
    m.metric,
    m.file,
    if (m.symbol.isNotEmpty) m.symbol,
  ].join(' ');
  // `--` could end the HTML comment early.
  return '<!-- dart_ratchet:line ${printable(key).replaceAll('--', '- - ')} -->';
}

/// The violations that made the check fail.
List<Finding> blockingFindings(Report report) =>
    _active(report, Severity.error);

List<Finding> _active(Report report, Severity severity) => [
  for (final f in report.findings)
    if (!f.isExisting && f.severity == severity) f,
];

String _heading(List<SummaryCheck> checks, int errors) {
  if (errors > 0) {
    final fixes = counted(errors, 'fix', plural: 'fixes');
    return '❌ Quality check: $fixes required';
  }
  return checks.every((c) => c.passed)
      ? '✅ Quality check: no problems'
      : '❌ Quality check: some checks failed';
}

String _settings(Report report) {
  final disabled = [
    for (final m in report.metrics)
      if (!m.enabled) code(m.id),
  ];
  return 'Disabled metrics: '
      '${disabled.isEmpty ? 'none' : disabled.join(', ')} / '
      'Suppression comments: ${report.suppressions.length}'
      '${report.isGrowthUnjudged ? ' / $notJudged' : ''}';
}

List<String> _list(String title, List<String> items) => items.isEmpty
    ? const []
    : ['', '### $title', '', ...items.take(_maxItems), ..._rest(items.length)];

List<String> _rest(int count) =>
    count > _maxItems ? ['', '${count - _maxItems} more not shown'] : const [];

String _counts(List<(String, int)> counts, {required String none}) {
  final text = [
    for (final (noun, count) in counts)
      if (count > 0) counted(count, noun),
  ].join(', ');
  return text.isEmpty ? none : text;
}

String _testDetail(TestResult result, List<String> counts) {
  if (result.isEmpty) return 'No tests ran';
  return [
    if (!result.success && result.failures.isEmpty) 'The run failed',
    ...counts,
    if (result.skipped > 0) '${result.skipped} skipped',
  ].join(', ');
}

String _problem(Problem p) {
  final line = p.line == null ? '' : ':${p.line}';
  final place = p.file.isEmpty ? '' : '${code('${p.file}$line')} ';
  final message = p.message.isEmpty ? '' : ': ${code(p.message)}';
  return '$place${code(p.title)}$message';
}

/// Leaves out the line for per-file metrics, because we cannot tell which
/// occurrences are the added ones.
String _place(Finding f) {
  final m = f.measurement;
  return m.symbol.isEmpty
      ? code(m.file)
      : '${code('${m.file}:${m.line}')} ${code(m.symbol)}';
}

String _label(Report report, Finding f) =>
    report.metrics
        .where((m) => m.id == f.measurement.metric)
        .firstOrNull
        ?.label ??
    code(f.measurement.metric);

String _describe(Report report, Finding f) {
  final Measurement(:value, :before) = f.measurement;
  final change = f.threshold != null
      ? 'is $value'
      : before != null && value > before
      ? 'increased by ${value - before}'
      : 'now at $value';
  final notes = [
    _change(f),
    if (f.threshold case final threshold?) 'limit $threshold',
    ?_baseline(f),
  ];
  return '${_label(report, f)} $change (${notes.join(', ')})';
}

String _change(Finding f) =>
    '${f.measurement.before ?? '—'} → ${f.measurement.value}';

/// Null if it equals the value before, to avoid showing the same number twice.
String? _baseline(Finding f) =>
    f.baseline == null || f.baseline == f.measurement.before
    ? null
    : 'reference ${f.baseline}';
