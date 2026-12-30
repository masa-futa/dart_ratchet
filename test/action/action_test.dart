@TestOn('!windows')
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _marker = '<!-- dart_ratchet:summary -->';

/// A function with complexity [cases] + 1.
String _source(int cases, [String name = 'f']) =>
    'void $name(int a) {${'if (a > 0) print(a);' * cases}}\n';

late String _cli;

void main() {
  setUpAll(() {
    final directory = Directory.systemTemp.createTempSync('dart_ratchet_cli_');
    addTearDown(() => directory.deleteSync(recursive: true));
    _cli = p.join(directory.path, 'dart_ratchet');
    _run('dart', ['compile', 'exe', 'bin/dart_ratchet.dart', '-o', _cli]);
  });

  group('measure', () {
    test('gives 1 for a regression above the threshold', () {
      final repo = _Repository({'lib/a.dart': _source(5)});
      final result = repo.pullRequest({'lib/a.dart': _source(20)}).measure();
      expect(result.outputs, containsPair('code', '1'));
      expect(result.outputs, containsPair('passed', 'false'));
      expect(result.summary, startsWith('$_marker\n'));
      expect(result.summary, contains('| 6 → 21 | 15 |'));
      expect(
        result.stepSummary,
        contains('error lib/a.dart:1 f: Cyclomatic complexity 21'),
      );
    });

    test('gives 0 if existing violations are left alone', () {
      final repo = _Repository({'lib/a.dart': _source(20)});
      final result = repo.pullRequest({'lib/b.dart': _source(1)}).measure();
      expect(result.outputs, containsPair('code', '0'));
      expect(result.outputs, containsPair('passed', 'true'));
    });

    test(
      'does not blame the PR for violations added to main after it branched',
      () {
        final repo = _Repository({'lib/a.dart': _source(1)})
          ..commitToMain({'lib/a.dart': _source(20)});
        final result = repo.pullRequest({
          'lib/b.dart': _source(1),
        }, from: 'main~1').measure();
        expect(result.outputs, containsPair('code', '0'));
      },
    );

    test('compares with the merge base if HEAD is not the merge commit', () {
      final repo = _Repository({'lib/a.dart': _source(20)});
      final pull = repo.pullRequest({'lib/b.dart': _source(20)});
      final result = pull.measure(checkout: 'topic', depth: null);
      expect(result.outputs, containsPair('code', '1'));
      expect(result.summary, contains('❌ Quality check: 1 fix required'));
    });

    test('fetches the base commit even in a clone with only HEAD', () {
      final repo = _Repository({'lib/a.dart': _source(20)});
      final pull = repo.pullRequest({'lib/b.dart': _source(1)});
      expect(pull.measure(depth: 1).outputs, containsPair('code', '0'));
    });

    test('does not make a full clone shallow', () {
      final repo = _Repository({'lib/a.dart': _source(1)});
      final result = repo
          .pullRequest({'lib/b.dart': _source(1)})
          .measure(depth: null);
      expect(
        _git(result.clone, ['rev-parse', '--is-shallow-repository']),
        'false',
      );
      expect(
        _git(result.clone, ['worktree', 'list']).split('\n'),
        hasLength(1),
      );
    });

    test('gives 2 if the base commit cannot be measured and there is no '
        'baseline', () {
      final repo = _Repository({'lib/a.dart': 'void f( {'});
      final result = repo.pullRequest({'lib/a.dart': _source(1)}).measure();
      expect(result.outputs, containsPair('code', '2'));
      expect(result.outputs, containsPair('passed', 'false'));
      expect(
        result.out,
        contains(
          '::error title=dart_ratchet::Could not measure the base commit',
        ),
      );
      expect(result.out, contains('The base commit may have a syntax error'));
      expect(result.summary, contains('Could not read the results'));
    });

    test('suggests a fetch-depth if the merge base cannot be fetched', () {
      final repo = _Repository({'lib/a.dart': _source(1)});
      final pull = repo.pullRequest({'lib/b.dart': _source(1)});
      final result = pull.measure(checkout: 'topic', depth: 1);
      expect(result.outputs, containsPair('code', '2'));
      expect(result.out, contains('fetch-depth: 0'));
    });

    test('does not fetch LFS files when checking out the base commit', () {
      final repo = _Repository({
        'lib/a.dart': _source(1),
        '.gitattributes': '*.bin filter=fake',
        'x.bin': 'x',
      });
      final result = repo
          .pullRequest({'lib/b.dart': _source(1)})
          .measure(
            environment: {
              'GIT_CONFIG_COUNT': '2',
              'GIT_CONFIG_KEY_0': 'filter.fake.smudge',
              'GIT_CONFIG_VALUE_0': r'test "$GIT_LFS_SKIP_SMUDGE" = 1 && cat',
              'GIT_CONFIG_KEY_1': 'filter.fake.required',
              'GIT_CONFIG_VALUE_1': 'true',
            },
          );
      expect(result.outputs, containsPair('code', '0'));
    });

    test('fails without measuring on pull_request_target', () {
      final repo = _Repository({'lib/a.dart': _source(1)});
      final result = repo
          .pullRequest({'lib/a.dart': _source(20)})
          .measure(
            checkout: 'main',
            environment: {'GITHUB_EVENT_NAME': 'pull_request_target'},
          );
      expect(result.outputs, containsPair('code', '2'));
      expect(result.outputs, containsPair('passed', 'false'));
    });

    test('uses the baseline if the base commit cannot be measured', () {
      final repo = _Repository({'lib/a.dart': 'void f( {'});
      final result = repo.pullRequest({
        'lib/a.dart': _source(1),
        'quality_baseline.json': jsonEncode({
          'schemaVersion': 1,
          'metrics': <String>[],
          'entries': <Object>[],
        }),
      }).measure();
      expect(
        result.out,
        contains(
          '::warning title=dart_ratchet::Could not measure the base commit',
        ),
      );
      expect(result.outputs, containsPair('code', '0'));
    });

    test('compares cycles with the base when the PR turns that on, without '
        'generated parts that are not committed', () {
      const b = "import 'a.dart';\nclass B { Generated? g; }\n";
      Map<String, Object?> measure(String bSource) {
        final repo = _Repository({
          '.gitignore': '*.g.dart',
          'lib/a.dart':
              "import 'b.dart';\npart 'a.g.dart';\nclass A { B? b; }\n",
          'lib/b.dart': b,
        });
        final pull = repo.pullRequest({
          'quality.yaml': 'metrics: {circular-dependency: true}',
          'lib/a.g.dart': "part of 'a.dart';\nclass Generated {}\n",
          'lib/b.dart': bSource,
        });
        final report = jsonDecode(
          File(pull.measure().outputs['report']!).readAsStringSync(),
        ) as Map<String, Object?>;
        expect((report['dependencies']! as Map)['compared'], isTrue);
        return report;
      }

      expect(measure('$b// Changed.\n')['findings'], isEmpty);
      expect(measure('$b// Changed.\nA? a;\n')['findings'], hasLength(1));
    });

    test('measures the base commit with the config of the PR', () {
      final repo = _Repository({
        'lib/a.dart': _source(8),
        'quality.yaml': 'metrics: {cyclomatic-complexity: false}',
      });
      final pull = repo.pullRequest({
        'quality.yaml': 'metrics: {cyclomatic-complexity: {threshold: 5}}',
      });
      final result = pull.measure();
      expect(result.outputs, containsPair('code', '0'));
    });

    test('measures a package added by the PR and gives it its own summary', () {
      final repo = _Repository({'README.md': ''});
      final result = repo
          .pullRequest({'packages/x/lib/a.dart': _source(20)})
          .measure(directory: './packages/x/');
      expect(result.outputs, containsPair('code', '1'));
      expect(
        result.summary,
        startsWith('<!-- dart_ratchet:summary packages/x -->\n'),
      );
    });

    test('includes the analysis and test results in the verdict', () {
      final repo = _Repository({'lib/a.dart': _source(1)});
      final pull = repo.pullRequest({'tests.json': '{"type":"done"'});
      final result = pull.measure(environment: {'TESTS': 'tests.json'});
      expect(result.outputs, containsPair('code', '2'));
      expect(
        result.summary,
        contains('| Tests | ❌ | Could not read the results |'),
      );
    });

    test('a file name cannot create a log command', () {
      final repo = _Repository({'lib/a.dart': _source(1)});
      final result = repo.pullRequest({
        'lib/b\n::error::x.dart': 'void f( {',
      }).measure();
      expect(result.outputs, containsPair('code', '2'));
      expect(result.out, isNot(contains('\n::error::x')));
    });
  });

  group('post the summary', () {
    test('updates its own comment that has the marker', () {
      final calls = _comment(
        comments: [
          {'id': 1, 'login': 'someone', 'body': '$_marker\nquoted by someone'},
          {
            'id': 2,
            'login': 'github-actions[bot]',
            'body': 'from another workflow',
          },
          {
            'id': 3,
            'login': 'github-actions[bot]',
            'body': '<!-- dart_ratchet:summary packages/x -->\nother package',
          },
          {
            'id': 4,
            'login': 'github-actions[bot]',
            'body': '$_marker\nprevious',
          },
        ],
        summary: '$_marker\n@current `x`\n',
      ).calls;
      expect(calls, [
        ('PATCH repos/o/r/issues/comments/4', '$_marker\n@current `x`\n'),
      ]);
    });

    test('adds a comment if there is none', () {
      final calls = _comment(comments: [], summary: '$_marker\nx').calls;
      expect(calls, [('POST repos/o/r/issues/7/comments', '$_marker\nx')]);
    });

    test(
      'without a summary, replaces an old pass with a note about the failure',
      () {
        final calls = _comment(
          comments: [
            {'id': 4, 'login': 'github-actions[bot]', 'body': '$_marker\n✅'},
          ],
        ).calls;
        final [(target, body)] = calls;
        expect(target, 'PATCH repos/o/r/issues/comments/4');
        expect(body, startsWith('$_marker\n## ❌'));
      },
    );

    test('updates the comment of a package that the PR removed', () {
      final calls = _comment(
        directory: 'packages/gone',
        comments: [
          {'id': 1, 'login': 'github-actions[bot]', 'body': '$_marker\n✅'},
          {
            'id': 2,
            'login': 'github-actions[bot]',
            'body': '<!-- dart_ratchet:summary packages/gone -->\n✅',
          },
        ],
      ).calls;
      expect(calls.single.$1, 'PATCH repos/o/r/issues/comments/2');
    });

    test('exits with 0 and a warning if it has no permission', () {
      final result = _comment(comments: null, summary: '$_marker\nx');
      expect(result.calls, isEmpty);
      expect(result.out, contains('::warning title=dart_ratchet::'));
    });
  });

  group('post line comments', () {
    const body = '`f`: is 21';
    final item = {
      'path': 'lib/a.dart',
      'line': 1,
      'marker': '<!-- m -->',
      'body': body,
    };

    test(
      'posts on the line that caused the failure, at the PR head commit',
      () {
        final result = _lineComments([item]);
        final (target, sent) = result.calls.single;
        expect(target, 'POST repos/o/r/pulls/7/comments');
        expect(sent, {
          'body': '<!-- m -->\n$body',
          'path': 'packages/x/lib/a.dart',
          'line': 1,
          'side': 'RIGHT',
          'commit_id': result.head,
        });
      },
    );

    test('posts on the file if the line is rejected', () {
      final calls = _lineComments([item], rejectsLines: '422').calls;
      expect(calls.map((c) => c.$2['subject_type']), [null, 'file']);
      expect(calls.last.$2, isNot(contains('line')));
    });

    test('stops at a permission error or rate limit', () {
      final other = {...item, 'marker': '<!-- n -->'};
      final result = _lineComments([item, other], rejectsLines: '403');
      expect(result.calls, hasLength(1));
      expect(result.out, contains('HTTP 403'));
    });

    test('does not count files that the PR did not change', () {
      final calls = _lineComments([
        for (var i = 0; i < 10; i++) {...item, 'path': 'lib/$i.dart'},
        item,
      ]).calls;
      expect(calls.single.$2, containsPair('path', 'packages/x/lib/a.dart'));
    });

    test('posts on the line even in a clone with only HEAD', () {
      final calls = _lineComments([item], depth: 1).calls;
      expect(calls.single.$2, containsPair('line', 1));
    });

    test(
      'posts on the file for metrics without a line, and if the merge result '
      'shifts the lines',
      () {
        final wholeFile = _lineComments([
          {...item, 'line': null},
        ]).calls.single;
        final moved = _lineComments([item], isMoved: true).calls.single;
        for (final (_, sent) in [wholeFile, moved]) {
          expect(sent, containsPair('subject_type', 'file'));
        }
      },
    );

    test('updates an earlier comment only if the content differs', () {
      List<(String, Map<String, Object?>)> calls(String login, String body) =>
          _lineComments(
            [item],
            comments: [
              {'id': 5, 'login': login, 'body': body},
            ],
          ).calls;
      const bot = 'github-actions[bot]';
      expect(calls(bot, '<!-- m -->\n$body'), isEmpty);
      final (target, sent) = calls(bot, '<!-- m -->\nold').single;
      expect(target, 'PATCH repos/o/r/pulls/comments/5');
      expect(sent, {'body': '<!-- m -->\n$body'});
      expect(calls('someone', '<!-- m -->\nold').single.$1, startsWith('POST'));
    });

    test('posts up to 10 comments, and exits with 0 without permission', () {
      final items = [
        for (var i = 0; i < 12; i++) {...item, 'marker': '<!-- $i -->'},
      ];
      expect(_lineComments(items).calls, hasLength(10));
      final denied = _lineComments(items, comments: null);
      expect(denied.calls, isEmpty);
      expect(denied.out, contains('::warning title=dart_ratchet::'));
    });
  });
}

/// Runs line_comments.sh for the package `packages/x` with a fake `gh`.
({String out, String head, List<(String, Map<String, Object?>)> calls})
_lineComments(
  List<Map<String, Object?>> items, {
  List<Map<String, Object>>? comments = const [],
  String rejectsLines = '',
  bool isMoved = false,
  int? depth,
}) {
  final repo = _Repository({'packages/x/lib/a.dart': 'var a;'});
  if (isMoved) repo.commitToMain({'packages/x/lib/a.dart': '\nvar a;'});
  repo.pullRequest({'b': ''}, from: isMoved ? 'main~1' : 'main');
  final directory = _fakeGh(comments: comments, rejectsLines: rejectsLines);
  final annotations = File(p.join(directory, 'annotations.json'))
    ..writeAsStringSync(jsonEncode(items));
  final head = _git(repo.path, ['rev-parse', 'topic']);
  final checkout = depth == null
      ? repo.path
      : _clone(repo.path, 'merged', depth);
  final out = _run(
    'bash',
    [p.absolute('action/line_comments.sh')],
    directory: checkout,
    environment: {
      'WRITE_INTERVAL': '0',
      'PATH': '$directory:${Platform.environment['PATH']}',
      'ANNOTATIONS': annotations.path,
      'WORKING_DIRECTORY': 'packages/x',
      'PR_NUMBER': '7',
      'PR_HEAD_SHA': head,
      'GITHUB_REPOSITORY': 'o/r',
    },
  );
  return (out: out, head: head, calls: _calls(directory));
}

final class _Repository {
  _Repository(Map<String, String> files) {
    _git(path, ['init', '-q', '-b', 'main']);
    // Like GitHub, allow fetching commits that are not at the tip of a branch.
    _git(path, ['config', 'uploadpack.allowAnySHA1InWant', 'true']);
    commitToMain(files);
  }

  final path = _temporary();

  void commitToMain(Map<String, String> files) => _commit(files);

  void _commit(Map<String, String> files) {
    files.forEach((name, content) {
      File(p.join(path, name))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(content);
    });
    _git(path, ['add', '-A']);
    _git(path, ['commit', '-q', '-m', 'x']);
  }

  /// Branches off [from], and creates in `merged` the same merge as GitHub's
  /// `refs/pull/N/merge`.
  _PullRequest pullRequest(Map<String, String> files, {String from = 'main'}) {
    _git(path, ['checkout', '-q', '-b', 'topic', from]);
    _commit(files);
    _git(path, ['checkout', '-q', '-b', 'merged', 'main']);
    _git(path, ['merge', '-q', '--no-ff', '-m', 'merge', 'topic']);
    return _PullRequest(path);
  }
}

final class _PullRequest {
  _PullRequest(this.origin);

  final String origin;

  _Measured measure({
    String checkout = 'merged',
    int? depth = 2,
    String directory = '.',
    Map<String, String> environment = const {},
  }) {
    final clone = _clone(origin, checkout, depth);
    final runner = _temporary();
    final output = File(p.join(runner, 'output'))..createSync();
    final step = File(p.join(runner, 'step'))..createSync();
    final out = _run(
      'bash',
      [p.absolute('action/measure.sh')],
      directory: clone,
      environment: {
        'CLI': _cli,
        'WORKING_DIRECTORY': directory,
        'GITHUB_EVENT_NAME': 'pull_request',
        'ANALYZE': '',
        'TESTS': '',
        'ARCH_TESTS': '',
        'PR_BASE_SHA': _git(origin, ['rev-parse', 'main']),
        'PR_HEAD_SHA': _git(origin, ['rev-parse', 'topic']),
        'RUNNER_TEMP': runner,
        'GITHUB_OUTPUT': output.path,
        'GITHUB_STEP_SUMMARY': step.path,
        ...environment,
      },
    );
    final outputs = {
      for (final line in output.readAsLinesSync())
        line.substring(0, line.indexOf('=')): line.substring(
          line.indexOf('=') + 1,
        ),
    };
    return (
      clone: clone,
      out: out,
      outputs: outputs,
      summary: switch (File(outputs['summary']!)) {
        final file when file.existsSync() => file.readAsStringSync(),
        _ => '',
      },
      stepSummary: step.readAsStringSync(),
    );
  }
}

typedef _Measured = ({
  String clone,
  String out,
  Map<String, String> outputs,
  String summary,
  String stepSummary,
});

/// Runs comment.sh with a fake `gh`. If [comments] is null, every API call
/// fails.
({String out, List<(String, String)> calls}) _comment({
  required List<Map<String, Object>>? comments,
  String? summary,
  String directory = '.',
}) {
  final work = _fakeGh(comments: comments);
  final file = File(p.join(work, 'summary.md'));
  if (summary != null) file.writeAsStringSync(summary);
  final out = _run(
    'bash',
    [p.absolute('action/comment.sh')],
    directory: work,
    environment: {
      'PATH': '$work:${Platform.environment['PATH']}',
      'SUMMARY': summary == null ? '' : file.path,
      'WORKING_DIRECTORY': directory,
      'PR_NUMBER': '7',
      'GITHUB_REPOSITORY': 'o/r',
    },
  );
  return (
    out: out,
    calls: [
      for (final (target, sent) in _calls(work))
        (target, sent['body']! as String),
    ],
  );
}

/// A directory with a fake `gh`. If [comments] is null, every API call fails.
String _fakeGh({
  required List<Map<String, Object>>? comments,
  String rejectsLines = '',
}) {
  final directory = _temporary();
  if (comments != null) {
    // `--paginate` prints the array of each page one after another.
    File(p.join(directory, 'pages')).writeAsStringSync(
      [
        for (final c in comments)
          jsonEncode([
            {
              'id': c['id'],
              'body': c['body'],
              'user': {'login': c['login']},
            },
          ]),
        '[]',
      ].join(),
    );
  }
  final gh = File(p.join(directory, 'gh'))
    ..writeAsStringSync('''
#!/usr/bin/env bash
here=\$(dirname "\$0")
[[ -f \$here/pages ]] || exit 1
if [[ \$3 == */files* ]]; then echo '[{"filename": "packages/x/lib/a.dart"}]'; exit; fi
if [[ \$2 == --paginate ]]; then cat "\$here/pages"; exit; fi
sent=\$(jq -c --arg target "\$3 \$4" '{target: \$target, sent: .}')
echo "\$sent" >>"\$here/log"
if [[ -n '$rejectsLines' && \$sent == *'"line":'* ]]; then
  echo 'gh: rejected (HTTP $rejectsLines)' >&2
  exit 1
fi
''');
  _run('chmod', ['+x', gh.path]);
  return directory;
}

/// The method and URL, and the body, of each call to the fake `gh`.
List<(String, Map<String, Object?>)> _calls(String directory) {
  final log = File(p.join(directory, 'log'));
  if (!log.existsSync()) return const [];
  return [
    for (final line in log.readAsLinesSync())
      if (jsonDecode(line) case {
        'target': final String target,
        'sent': final Map<String, Object?> sent,
      })
        (target, sent),
  ];
}

String _clone(String origin, String branch, int? depth) {
  final clone = p.join(_temporary(), 'clone');
  _git(origin, [
    'clone',
    '-q',
    if (depth != null) '--depth=$depth',
    '--branch=$branch',
    'file://$origin',
    clone,
  ]);
  return clone;
}

String _temporary() {
  final directory = Directory.systemTemp.createTempSync('dart_ratchet_test_');
  addTearDown(() => directory.deleteSync(recursive: true));
  return directory.resolveSymbolicLinksSync();
}

String _git(String directory, List<String> arguments) => _run('git', [
  ...['-c', 'user.name=test', '-c', 'user.email=test@example.com'],
  ...['-c', 'commit.gpgsign=false'],
  ...arguments,
], directory: directory).trim();

String _run(
  String executable,
  List<String> arguments, {
  String? directory,
  Map<String, String>? environment,
}) {
  final result = Process.runSync(
    executable,
    arguments,
    workingDirectory: directory,
    environment: environment,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  if (result.exitCode != 0) {
    fail(
      '$executable gave ${result.exitCode}: ${result.stdout}${result.stderr}',
    );
  }
  return '${result.stdout}';
}
