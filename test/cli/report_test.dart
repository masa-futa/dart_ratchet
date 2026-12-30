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
    'test': {'id': 1, 'name': 'rule', 'suiteID': 0, 'url': url},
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
  test('matches the sample Markdown, and comments only on the causes of the '
      'failure', () async {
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
            'Cyclomatic complexity is 18 (12 → 18, limit 15)',
        'marker':
            '<!-- dart_ratchet:line cyclomatic-complexity '
            'lib/cart_notifier.dart CartNotifier.applyCoupon -->',
      },
    ]);
  });

  test(
    'leaves out checks that were not given, and gives 0 if all pass',
    () async {
      final project = TestProject({'r.json': _report()});
      final result = await project.run(['report', '--input=r.json']);
      expect(result.code, 0);
      expect(result.out, '''
${summaryMarker('')}
## ✅ Quality check: no problems

| Check | Result | Details |
| --- | --- | --- |
| Quality metrics | ✅ | No regressions |

Disabled metrics: `lcom4` / Suppression comments: 1
''');
    },
  );

  test('gives 1 if only another check failed', () async {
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
    expect(result.out, contains('## ❌ Quality check: some checks failed'));
    expect(result.out, contains('| dart analyze | ✅ | No issues |'));
    expect(result.out, contains('| Dependency rules | ❌ | 1 violation |'));
    expect(
      result.out,
      contains('### Dependency rule violations\n\n- `rule`\n'),
    );
  });

  test('does not pass if no tests ran or the run failed', () async {
    for (final (source, detail) in [
      ('{"type":"done","success":true}', 'No tests ran'),
      (_tests(hidden: true), 'No tests ran'),
      (_tests(success: false), 'The run failed, 1 passed'),
    ]) {
      final project = TestProject({'r.json': _report(), 't.jsonl': source});
      final result = await project.run([
        'report',
        '--input=r.json',
        '--tests=t.jsonl',
      ]);
      expect(result.code, 1, reason: detail);
      expect(result.out, contains('| Tests | ❌ | $detail |'));
    }
  });

  test(
    'gives 2 for unreadable input even if there are failures, but writes the '
    'summary',
    () async {
      for (final (option, name, source) in [
        ('analyze', 'dart analyze', null),
        ('analyze', 'dart analyze', ''),
        ('analyze', 'dart analyze', '{"version":2,"diagnostics":[]}'),
        ('analyze', 'dart analyze', '{"version":1}'),
        ('tests', 'Tests', ''),
        ('tests', 'Tests', _tests(success: null)),
        ('tests', 'Tests', _tests().split('\n').take(2).join('\n')),
        ('tests', 'Tests', '${_tests().split('\n').first}\n{"type":"te'),
        ('arch-tests', 'Dependency rules', '[]'),
        for (final url in ['file://host/x', 'file:///a?q'])
          ('tests', 'Tests', _tests(result: 'failure', url: url)),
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
        expect(result.err, isNot(contains('Internal error')));
        expect(result.out, startsWith('${summaryMarker('')}\n'));
        expect(
          result.out,
          contains('| $name | ❌ | Could not read the results |'),
        );
        expect(result.out, contains('### Must fix'));
      }
    },
  );

  test(
    'writes the summary and an empty list of comments even if the check result '
    'is unreadable',
    () async {
      final project = TestProject({'r.json': '{}', 'a.json': _cleanAnalyze});
      final result = await project.run([
        'report',
        '--input=r.json',
        '--analyze=a.json',
        '--annotations=n.json',
      ]);
      expect(result.code, 2);
      expect(
        result.out,
        contains('| Quality metrics | ❌ | Could not read the results |'),
      );
      expect(result.out, contains('| dart analyze | ✅ | No issues |'));
      expect(jsonDecode(project.read('n.json')), isEmpty);
    },
  );

  test('a missing --input is a usage error', () async {
    final result = await TestProject({}).run(['report']);
    expect(result.code, 2);
    expect(result.err, contains('--input is required.'));
  });
}
