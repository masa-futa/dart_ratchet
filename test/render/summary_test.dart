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
      label: '指標',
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
  test('変更前が分からなければ — とし、基準は分けて書く', () {
    expect(
      _render([_finding(baseline: 16)]),
      contains('| `lib/a.dart:1` `f` | 指標 | — → 18 | 15、基準 16 |'),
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
      contains('- `lib/a.dart`: 指標が18です(18 → 18、基準 3)'),
    );
  });

  test('既存の違反は出さない', () {
    final text = _render([_finding(status: FindingStatus.existing)]);
    expect(text, contains('問題ありません'));
    expect(text, isNot(contains('lib/a.dart')));
  });

  test('値の理由は折りたたみに入れる', () {
    expect(
      _render([
        _finding(details: ['a, <b>']),
      ]),
      contains(
        '\n\n<details><summary>値の理由</summary>\n\n'
        '- `lib/a.dart:1` `f`: `a, <b>`\n\n</details>\n',
      ),
    );
  });

  test('コード由来の文字列で崩れない', () {
    expect(code('a\r\n\tb'), '`a b`');
    expect(code('`x``'), '``` `x`` ```');
    expect(code(''), '` `');
    expect(code('😀' * 301), '`${'😀' * 300}…`');
    expect(
      _render([_finding(symbol: 'C.|\n@user <img>')]),
      contains(r'| `lib/a.dart:1` `C.\| @user <img>` | 指標 | — → 18 | 15 |'),
    );
  });

  test('各節は20件まで。見出しは全件を数える', () {
    final text = _render([
      for (var i = 0; i < 23; i++) _finding(symbol: 'f$i'),
    ]);
    expect(text, contains('23件の修正が必要です'));
    expect(text, contains('`f19`'));
    expect(text, isNot(contains('`f20`')));
    expect(text, contains('|\n\nほか3件\n'));
  });

  test('全体は 60,000 文字まで。末尾の設定は残す', () {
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
    expect(text, endsWith('\n長いため、続きを省きました。\n\n無効な指標: なし / 除外コメント: 0件\n'));
  });

  test('折りたたみの途中で切っても閉じる', () {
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
    expect(text, contains('- xxxxxxxxxxxxxxxxxxxx\n\n</details>\n\n長いため'));
    expect(text, endsWith('\nend\n'));
  });
}
