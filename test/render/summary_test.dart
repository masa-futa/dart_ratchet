import 'package:dart_ratchet/src/external/problem.dart';
import 'package:dart_ratchet/src/external/test_output.dart';
import 'package:dart_ratchet/src/model/measurement.dart';
import 'package:dart_ratchet/src/model/metric_descriptor.dart';
import 'package:dart_ratchet/src/model/report.dart';
import 'package:dart_ratchet/src/render/markdown.dart';
import 'package:dart_ratchet/src/render/summary.dart';
import 'package:test/test.dart';

Finding _finding({
  String symbol = 'f',
  int? before,
  int? baseline,
  int? threshold = 15,
  Severity severity = Severity.error,
  FindingStatus status = FindingStatus.worsened,
  List<String> details = const [],
}) => Finding(
  measurement: Measurement(
    metric: 'x',
    file: 'lib/a.dart',
    symbol: symbol,
    line: 1,
    value: 18,
    before: before,
    details: details,
  ),
  severity: severity,
  status: status,
  threshold: threshold,
  baseline: baseline,
);

Report _report(List<Finding> findings) => Report(
  files: 1,
  excludedFiles: 0,
  suppressed: 0,
  improved: 0,
  metrics: const [
    MetricInfo(
      id: 'x',
      label: 'Metric',
      kind: MetricKind.threshold,
      enabled: true,
      severity: Severity.error,
    ),
  ],
  suppressions: const [],
  findings: findings,
  measurements: const [],
);

String _render(List<Finding> findings) =>
    renderSummary([MetricsCheck(_report(findings))]);

void main() {
  test(
    'shows — if the value before is unknown, and the reference separately',
    () {
      expect(
        _render([_finding(baseline: 16)]),
        contains('| `lib/a.dart:1` `f` | Metric | — → 18 | 15, reference 16 |'),
      );
      expect(
        _render([
          _finding(
            symbol: '',
            before: 18,
            baseline: 3,
            threshold: null,
            severity: Severity.warning,
          ),
        ]),
        contains('- `lib/a.dart`: Metric now at 18 (18 → 18, reference 3)'),
      );
    },
  );

  test('leaves out existing violations', () {
    final text = _render([_finding(status: FindingStatus.existing)]);
    expect(text, contains('no problems'));
    expect(text, isNot(contains('lib/a.dart')));
  });

  test('puts the reasons for the values in a collapsed section', () {
    expect(
      _render([
        _finding(details: ['a, <b>']),
      ]),
      contains(
        '\n\n<details><summary>Why these values</summary>\n\n'
        '- `lib/a.dart:1` `f`: `a, <b>`\n\n</details>\n',
      ),
    );
  });

  test('text from code does not break the Markdown', () {
    expect(code('a\r\n\tb'), '`a b`');
    expect(code('`x``'), '``` `x`` ```');
    expect(code(''), '` `');
    expect(code('😀' * 301), '`${'😀' * 300}…`');
    expect(
      _render([_finding(symbol: 'C.|\n@user <img>')]),
      contains(r'| `lib/a.dart:1` `C.\| @user <img>` | Metric | — → 18 | 15 |'),
    );
  });

  test('shows up to 20 items per section, but counts all in the heading', () {
    final text = _render([
      for (var i = 0; i < 23; i++) _finding(symbol: 'f$i'),
    ]);
    expect(text, contains('23 fixes required'));
    expect(text, contains('`f19`'));
    expect(text, isNot(contains('`f20`')));
    expect(text, contains('|\n\n3 more not shown\n'));
  });

  test(
    'is at most 60,000 characters long and keeps the settings at the end',
    () {
      final long = 'x' * 400;
      final findings = [
        for (var i = 0; i < 20; i++) ...[
          _finding(symbol: '$i$long', details: [long]),
          _finding(
            symbol: '$i$long',
            details: [long],
            severity: Severity.warning,
          ),
        ],
      ];
      final failures = List.filled(
        20,
        Problem(title: long, message: long, file: long),
      );
      final tests = TestResult(
        succeeded: 0,
        skipped: 0,
        failures: failures,
        success: false,
      );
      final text = renderSummary([
        TestCheck(tests),
        ArchTestCheck(tests),
        MetricsCheck(_report(findings)),
      ]);
      expect(text.length, inInclusiveRange(50000, 60000));
      expect(
        text,
        endsWith(
          '\nThe rest was too long to show.\n\n'
          'Disabled metrics: none / Suppression comments: 0\n',
        ),
      );
    },
  );

  test('closes a collapsed section that is cut in the middle', () {
    final text = joinWithin(
      120,
      lines: [
        '<details><summary>a</summary>',
        '',
        for (var i = 0; i < 9; i++) '- ${'x' * 20}',
      ],
      footer: ['', 'end'],
    );
    expect(text.length, lessThanOrEqualTo(120));
    expect(
      text,
      contains('- xxxxxxxxxxxxxxxxxxxx\n\n</details>\n\nThe rest was too long'),
    );
    expect(text, endsWith('\nend\n'));
  });
}
