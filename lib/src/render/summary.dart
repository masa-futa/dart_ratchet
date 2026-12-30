import '../external/analyze_output.dart';
import '../external/problem.dart';
import '../external/test_output.dart';
import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import '../model/report.dart';
import 'markdown.dart';
import 'printable.dart';

/// 同じ PR のコメントを見つけて更新するための目印。[id] は、1つの PR に要約が複数あるときの区別。
///
/// Action の action/comment.sh も同じ形を使う。
String summaryMarker(String id) =>
    '<!-- dart_ratchet:summary${id.isEmpty ? '' : ' ${printable(id)}'} -->';

/// GitHub のコメントの上限は 65,536 文字。
const _maxLength = 60000;

const _maxItems = 20;

/// 要約に載せるチェックの1つ。
sealed class SummaryCheck {
  const SummaryCheck();

  String get name;
  bool get passed;
  String get detail;

  /// 失敗の内訳。見出しから始まる行。
  List<String> get section;
}

/// 結果を読めなかったチェック。
final class UnreadableCheck extends SummaryCheck {
  const UnreadableCheck(this.name);

  @override
  final String name;

  @override
  bool get passed => false;

  @override
  String get detail => '結果を読めませんでした';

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
    ('エラー', result.errors.length),
    ('警告', result.warnings.length),
    ('情報', result.infos),
  ], none: '問題なし');

  @override
  List<String> get section => _list('dart analyze の指摘', [
    for (final p in result.errors) '- エラー ${_problem(p)}',
    for (final p in result.warnings) '- 警告 ${_problem(p)}',
  ]);
}

final class TestCheck extends SummaryCheck {
  const TestCheck(this.result);

  static const checkName = 'テスト';

  final TestResult result;

  @override
  String get name => checkName;

  @override
  bool get passed => result.passed;

  @override
  String get detail => _testDetail(result, [
    if (result.failures.isNotEmpty) '${result.failures.length}件失敗',
    '${result.succeeded}件成功',
  ]);

  @override
  List<String> get section =>
      _list('失敗したテスト', [for (final p in result.failures) '- ${_problem(p)}']);
}

/// 依存ルールを確かめるテスト。
final class ArchTestCheck extends SummaryCheck {
  const ArchTestCheck(this.result);

  static const checkName = '依存ルール';

  final TestResult result;

  @override
  String get name => checkName;

  @override
  bool get passed => result.passed;

  @override
  String get detail => _testDetail(result, [
    result.failures.isEmpty ? '違反なし' : '違反${result.failures.length}件',
  ]);

  @override
  List<String> get section =>
      _list('依存ルールの違反', [for (final p in result.failures) '- ${_problem(p)}']);
}

final class MetricsCheck extends SummaryCheck {
  const MetricsCheck(this.report);

  static const checkName = '品質指標';

  final Report report;

  @override
  String get name => checkName;

  @override
  bool get passed => report.passed;

  @override
  String get detail =>
      _counts([('悪化', report.errors), ('警告', report.warnings)], none: '悪化なし');

  @override
  List<String> get section => [..._blocking(), ..._recommended()];

  List<String> _blocking() {
    final findings = blockingFindings(report);
    if (findings.isEmpty) return const [];
    return [
      '',
      '### 修正が必要',
      '',
      '| 場所 | 指標 | 変更前 → 変更後 | 上限 |',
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
    [?f.threshold, ?_baseline(f)].join('、'),
  ].map((cell) => '| ${tableCell(cell)} ').followedBy(['|']).join();

  List<String> _recommended() {
    final findings = _active(report, Severity.warning);
    return [
      ..._list('確認をおすすめ', [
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
      '<details><summary>値の理由</summary>',
      '',
      ...reasons.take(_maxItems),
      ..._rest(reasons.length),
      '',
      '</details>',
    ];
  }
}

/// PR のコメントと実行結果ページに出す要約。
String renderSummary(List<SummaryCheck> checks, {String id = ''}) {
  final report = checks.whereType<MetricsCheck>().firstOrNull?.report;
  return joinWithin(
    _maxLength,
    lines: [
      summaryMarker(id),
      '## ${_heading(checks, report?.errors ?? 0)}',
      if (id.isNotEmpty) ...['', '対象: ${code(id)}'],
      '',
      '| チェック | 結果 | 詳細 |',
      '| --- | --- | --- |',
      for (final c in checks)
        '| ${c.name} | ${c.passed ? '✅' : '❌'} | ${c.detail} |',
      // 直すものを先に読めるよう、品質指標の内訳を上に置く。
      for (final c in checks.whereType<MetricsCheck>()) ...c.section,
      for (final c in checks)
        if (c is! MetricsCheck) ...c.section,
    ],
    footer: report == null ? const [] : ['', _settings(report)],
  );
}

/// 差分の行へのコメント。失敗の原因だけを、全件返す。
///
/// ファイル単位の指標では、どの行が増えた分か分からないので `line` を null にする。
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

/// 次の push で同じ指摘を見つけるための目印。行番号は変わるので含めない。
String _lineMarker(String id, Measurement m) {
  final key = [
    if (id.isNotEmpty) id,
    m.metric,
    m.file,
    if (m.symbol.isNotEmpty) m.symbol,
  ].join(' ');
  // `--` は、HTML のコメントを途中で閉じうる。
  return '<!-- dart_ratchet:line ${printable(key).replaceAll('--', '- - ')} -->';
}

/// 不合格の原因になった違反。
List<Finding> blockingFindings(Report report) =>
    _active(report, Severity.error);

List<Finding> _active(Report report, Severity severity) => [
  for (final f in report.findings)
    if (!f.isExisting && f.severity == severity) f,
];

String _heading(List<SummaryCheck> checks, int errors) {
  if (errors > 0) return '❌ 品質チェック: $errors件の修正が必要です';
  return checks.every((c) => c.passed)
      ? '✅ 品質チェック: 問題ありません'
      : '❌ 品質チェック: 失敗したチェックがあります';
}

String _settings(Report report) {
  final disabled = [
    for (final m in report.metrics)
      if (!m.enabled) code(m.id),
  ];
  return '無効な指標: ${disabled.isEmpty ? 'なし' : disabled.join(', ')} / '
      '除外コメント: ${report.suppressions.length}件';
}

List<String> _list(String title, List<String> items) => items.isEmpty
    ? const []
    : ['', '### $title', '', ...items.take(_maxItems), ..._rest(items.length)];

List<String> _rest(int count) =>
    count > _maxItems ? ['', 'ほか${count - _maxItems}件'] : const [];

String _counts(List<(String, int)> counts, {required String none}) {
  final text = [
    for (final (label, count) in counts)
      if (count > 0) '$label$count件',
  ].join('、');
  return text.isEmpty ? none : text;
}

String _testDetail(TestResult result, List<String> counts) {
  if (result.isEmpty) return 'テストが1件も実行されていません';
  return [
    if (!result.success && result.failures.isEmpty) '実行が失敗で終わりました',
    ...counts,
    if (result.skipped > 0) '${result.skipped}件スキップ',
  ].join('、');
}

String _problem(Problem p) {
  final line = p.line == null ? '' : ':${p.line}';
  final place = p.file.isEmpty ? '' : '${code('${p.file}$line')} ';
  final message = p.message.isEmpty ? '' : ': ${code(p.message)}';
  return '$place${code(p.title)}$message';
}

/// ファイル単位の指標では、どの出現が増えた分か分からないので行を出さない。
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
  final increase = f.threshold == null && before != null && value > before
      ? '${value - before}増えました'
      : '$valueです';
  final notes = [
    _change(f),
    if (f.threshold case final threshold?) '上限 $threshold',
    ?_baseline(f),
  ];
  return '${_label(report, f)}が$increase(${notes.join('、')})';
}

String _change(Finding f) =>
    '${f.measurement.before ?? '—'} → ${f.measurement.value}';

/// 変更前と同じなら、同じ数字を並べない。
String? _baseline(Finding f) =>
    f.baseline == null || f.baseline == f.measurement.before
    ? null
    : '基準 ${f.baseline}';
