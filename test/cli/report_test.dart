import 'dart:convert';
import 'dart:io';

import 'package:dart_ratchet/src/render/summary.dart';
import 'package:test/test.dart';

import '../support.dart';

String _fixture(String name) => File('test/fixtures/$name').readAsStringSync();

const _cleanAnalyze = '{"version":1,"diagnostics":[]}';

String _tests({
  String result = 'success',
  bool hidden = false,
  bool skipped = false,
  Object? success = true,
  String? url,
}) => [
  {
    'type': 'testStart',
    'test': {'id': 1, 'name': 'ルール', 'suiteID': 0, 'url': url},
  },
  {
    'type': 'testDone',
    'testID': 1,
    'result': result,
    'hidden': hidden,
    'skipped': skipped,
  },
  {'type': 'done', 'success': success},
].map(jsonEncode).join('\n');

String _report({List<Object?> findings = const []}) => jsonEncode({
  ...jsonDecode(_fixture('report.json')) as Map<String, Object?>,
  'findings': findings,
});

void main() {
  test('見本の Markdown と一致し、行へのコメントは失敗の原因だけ', () async {
    final project = TestProject({'report.json': _fixture('report.json')});
    for (final name in ['analyze.json', 'tests.jsonl']) {
      project.write(
        name,
        _fixture(name).replaceAll('{root}', project.root.path),
      );
    }
    project.write('arch.jsonl', _tests());
    final result = await project.run([
      'report',
      '--input=report.json',
      '--analyze=analyze.json',
      '--tests=tests.jsonl',
      '--arch-tests=arch.jsonl',
      '--output=summary.md',
      '--annotations=annotations.json',
    ]);
    expect(result.err, isEmpty);
    expect(result.code, 1);
    expect(result.out, isEmpty);
    expect(project.read('summary.md'), _fixture('summary.md'));
    expect(jsonDecode(project.read('annotations.json')), [
      {
        'path': 'lib/cart_notifier.dart',
        'line': 42,
        'body':
            '`CartNotifier.applyCoupon`: '
            '循環的複雑度が18です(12 → 18、上限 15)',
        'marker':
            '<!-- dart_ratchet:line cyclomatic-complexity '
            'lib/cart_notifier.dart CartNotifier.applyCoupon -->',
      },
    ]);
  });

  test('渡さないチェックは表に出さず、すべて合格なら 0', () async {
    final project = TestProject({'r.json': _report()});
    final result = await project.run(['report', '--input=r.json']);
    expect(result.code, 0);
    expect(result.out, '''
${summaryMarker('')}
## ✅ 品質チェック: 問題ありません

| チェック | 結果 | 詳細 |
| --- | --- | --- |
| 品質指標 | ✅ | 悪化なし |

無効な指標: `lcom4` / 除外コメント: 1件
''');
  });

  test('ほかのチェックだけが失敗したら 1', () async {
    final project = TestProject({
      'r.json': _report(),
      'a.json': _cleanAnalyze,
      't.jsonl': _tests(result: 'failure', success: false),
    });
    final result = await project.run([
      'report',
      '--input=r.json',
      '--analyze=a.json',
      '--arch-tests=t.jsonl',
    ]);
    expect(result.code, 1);
    expect(result.out, contains('## ❌ 品質チェック: 失敗したチェックがあります'));
    expect(result.out, contains('| dart analyze | ✅ | 問題なし |'));
    expect(result.out, contains('| 依存ルール | ❌ | 違反1件 |'));
    expect(result.out, contains('### 依存ルールの違反\n\n- `ルール`\n'));
  });

  test('テストが 0 件、または実行の失敗は、合格にしない', () async {
    for (final (source, detail) in [
      ('{"type":"done","success":true}', 'テストが1件も実行されていません'),
      (_tests(hidden: true), 'テストが1件も実行されていません'),
      (_tests(success: false), '実行が失敗で終わりました、1件成功'),
    ]) {
      final project = TestProject({'r.json': _report(), 't.jsonl': source});
      final result = await project.run([
        'report',
        '--input=r.json',
        '--tests=t.jsonl',
      ]);
      expect(result.code, 1, reason: detail);
      expect(result.out, contains('| テスト | ❌ | $detail |'));
    }
  });

  test('読めない入力は、失敗があっても 2。要約は書く', () async {
    for (final (option, name, source) in [
      ('analyze', 'dart analyze', null),
      ('analyze', 'dart analyze', ''),
      ('analyze', 'dart analyze', '{"version":2,"diagnostics":[]}'),
      ('analyze', 'dart analyze', '{"version":1}'),
      ('tests', 'テスト', ''),
      ('tests', 'テスト', _tests(success: null)),
      ('tests', 'テスト', _tests().split('\n').take(2).join('\n')),
      ('tests', 'テスト', '${_tests().split('\n').first}\n{"type":"te'),
      ('arch-tests', '依存ルール', '[]'),
      for (final url in ['file://host/x', 'file:///a?q'])
        ('tests', 'テスト', _tests(result: 'failure', url: url)),
    ]) {
      final project = TestProject({'report.json': _fixture('report.json')});
      if (source != null) project.write('x', source);
      final result = await project.run([
        'report',
        '--input=report.json',
        '--$option=x',
      ]);
      expect(result.code, 2, reason: '$option $source');
      expect(result.err, contains('--$option x: '));
      expect(result.err, isNot(contains('内部エラー')));
      expect(result.out, startsWith('${summaryMarker('')}\n'));
      expect(result.out, contains('| $name | ❌ | 結果を読めませんでした |'));
      expect(result.out, contains('### 修正が必要'));
    }
  });

  test('check の結果を読めなくても、要約と空のコメント一覧を書く', () async {
    final project = TestProject({'r.json': '{}', 'a.json': _cleanAnalyze});
    final result = await project.run([
      'report',
      '--input=r.json',
      '--analyze=a.json',
      '--annotations=n.json',
    ]);
    expect(result.code, 2);
    expect(result.out, contains('| 品質指標 | ❌ | 結果を読めませんでした |'));
    expect(result.out, contains('| dart analyze | ✅ | 問題なし |'));
    expect(jsonDecode(project.read('n.json')), isEmpty);
  });

  test('--input がなければ使い方の誤り', () async {
    final result = await TestProject({}).run(['report']);
    expect(result.code, 2);
    expect(result.err, contains('--input を指定してください'));
  });
}
