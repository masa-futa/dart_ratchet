@TestOn('!windows')
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _marker = '<!-- dart_ratchet:summary -->';

/// 複雑度が [cases] + 1 の関数。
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

  group('測る', () {
    test('しきい値を超えて悪化すれば 1', () {
      final repo = _Repository({'lib/a.dart': _source(5)});
      final result = repo.pullRequest({'lib/a.dart': _source(20)}).measure();
      expect(result.outputs, containsPair('code', '1'));
      expect(result.outputs, containsPair('passed', 'false'));
      expect(result.summary, startsWith('$_marker\n'));
      expect(result.summary, contains('| 6 → 21 | 15 |'));
      expect(result.stepSummary, contains('エラー lib/a.dart:1 f: 循環的複雑度 21'));
    });

    test('既存の違反に触れなければ 0', () {
      final repo = _Repository({'lib/a.dart': _source(20)});
      final result = repo.pullRequest({'lib/b.dart': _source(1)}).measure();
      expect(result.outputs, containsPair('code', '0'));
      expect(result.outputs, containsPair('passed', 'true'));
    });

    test('分岐の後に main が進んでも、その違反を PR のせいにしない', () {
      final repo = _Repository({'lib/a.dart': _source(1)})
        ..commitToMain({'lib/a.dart': _source(20)});
      final result = repo.pullRequest({
        'lib/b.dart': _source(1),
      }, from: 'main~1').measure();
      expect(result.outputs, containsPair('code', '0'));
    });

    test('マージ後のコミットでない HEAD では、分岐点と比べる', () {
      final repo = _Repository({'lib/a.dart': _source(20)});
      final pull = repo.pullRequest({'lib/b.dart': _source(20)});
      final result = pull.measure(checkout: 'topic', depth: null);
      expect(result.outputs, containsPair('code', '1'));
      expect(result.summary, contains('❌ 品質チェック: 1件の修正が必要です'));
    });

    test('HEAD だけの clone でも、分岐元を取得して比べる', () {
      final repo = _Repository({'lib/a.dart': _source(20)});
      final pull = repo.pullRequest({'lib/b.dart': _source(1)});
      expect(pull.measure(depth: 1).outputs, containsPair('code', '0'));
    });

    test('完全な clone を浅くしない', () {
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

    test('分岐元を測れず、ベースラインもなければ 2', () {
      final repo = _Repository({'lib/a.dart': 'void f( {'});
      final result = repo.pullRequest({'lib/a.dart': _source(1)}).measure();
      expect(result.outputs, containsPair('code', '2'));
      expect(result.outputs, containsPair('passed', 'false'));
      expect(result.out, contains('::error title=dart_ratchet::分岐元を測れず'));
      expect(result.out, contains('分岐元の構文エラーなどが原因です'));
      expect(result.summary, contains('結果を読めませんでした'));
    });

    test('分岐点を取得できなければ、fetch-depth を案内する', () {
      final repo = _Repository({'lib/a.dart': _source(1)});
      final pull = repo.pullRequest({'lib/b.dart': _source(1)});
      final result = pull.measure(checkout: 'topic', depth: 1);
      expect(result.outputs, containsPair('code', '2'));
      expect(result.out, contains('fetch-depth: 0'));
    });

    test('分岐元の checkout で、LFS の実体を取りに行かない', () {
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

    test('pull_request_target では測らずに失敗にする', () {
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

    test('分岐元を測れなくても、ベースラインがあれば判定する', () {
      final repo = _Repository({'lib/a.dart': 'void f( {'});
      final result = repo.pullRequest({
        'lib/a.dart': _source(1),
        'quality_baseline.json': jsonEncode({
          'schemaVersion': 1,
          'metrics': <String>[],
          'entries': <Object>[],
        }),
      }).measure();
      expect(result.out, contains('::warning title=dart_ratchet::分岐元を測れなかった'));
      expect(result.outputs, containsPair('code', '0'));
    });

    test('分岐元は、PR の設定で測る', () {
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

    test('PR で足したパッケージも測り、要約を区別する', () {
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

    test('解析とテストの結果も合否に入れる', () {
      final repo = _Repository({'lib/a.dart': _source(1)});
      final pull = repo.pullRequest({'tests.json': '{"type":"done"'});
      final result = pull.measure(environment: {'TESTS': 'tests.json'});
      expect(result.outputs, containsPair('code', '2'));
      expect(result.summary, contains('| テスト | ❌ | 結果を読めませんでした |'));
    });

    test('ファイル名から、ログのコマンドを作らせない', () {
      final repo = _Repository({'lib/a.dart': _source(1)});
      final result = repo.pullRequest({
        'lib/b\n::error::x.dart': 'void f( {',
      }).measure();
      expect(result.outputs, containsPair('code', '2'));
      expect(result.out, isNot(contains('\n::error::x')));
    });
  });

  group('投稿する', () {
    test('目印のある自分のコメントを更新する', () {
      final calls = _comment(
        comments: [
          {'id': 1, 'login': 'someone', 'body': '$_marker\n他人の引用'},
          {'id': 2, 'login': 'github-actions[bot]', 'body': '別の bot の投稿'},
          {
            'id': 3,
            'login': 'github-actions[bot]',
            'body': '<!-- dart_ratchet:summary packages/x -->\n別のパッケージ',
          },
          {'id': 4, 'login': 'github-actions[bot]', 'body': '$_marker\n前回'},
        ],
        summary: '$_marker\n@今回 `x`\n',
      ).calls;
      expect(calls, [
        ('PATCH repos/o/r/issues/comments/4', '$_marker\n@今回 `x`\n'),
      ]);
    });

    test('なければ足す', () {
      final calls = _comment(comments: [], summary: '$_marker\nx').calls;
      expect(calls, [('POST repos/o/r/issues/7/comments', '$_marker\nx')]);
    });

    test('要約がなければ、失敗したことを書いて古い合格を消す', () {
      final calls = _comment(
        comments: [
          {'id': 4, 'login': 'github-actions[bot]', 'body': '$_marker\n✅'},
        ],
      ).calls;
      final [(target, body)] = calls;
      expect(target, 'PATCH repos/o/r/issues/comments/4');
      expect(body, startsWith('$_marker\n## ❌'));
    });

    test('PR でなくなったパッケージでは、そのパッケージのコメントを更新する', () {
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

    test('権限がなくても 0 で終わり、注意を出す', () {
      final result = _comment(comments: null, summary: '$_marker\nx');
      expect(result.calls, isEmpty);
      expect(result.out, contains('::warning title=dart_ratchet::'));
    });
  });

  group('行に投稿する', () {
    const body = '`f`: 21です';
    final item = {
      'path': 'lib/a.dart',
      'line': 1,
      'marker': '<!-- m -->',
      'body': body,
    };

    test('原因の行に、PR の先頭のコミットで投稿する', () {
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
    });

    test('行を断られたら、ファイルに投稿する', () {
      final calls = _lineComments([item], rejectsLines: '422').calls;
      expect(calls.map((c) => c.$2['subject_type']), [null, 'file']);
      expect(calls.last.$2, isNot(contains('line')));
    });

    test('権限や回数の制限なら、続けずにやめる', () {
      final other = {...item, 'marker': '<!-- n -->'};
      final result = _lineComments([item, other], rejectsLines: '403');
      expect(result.calls, hasLength(1));
      expect(result.out, contains('HTTP 403'));
    });

    test('PR で変わっていないファイルは、件数に入れない', () {
      final calls = _lineComments([
        for (var i = 0; i < 10; i++) {...item, 'path': 'lib/$i.dart'},
        item,
      ]).calls;
      expect(calls.single.$2, containsPair('path', 'packages/x/lib/a.dart'));
    });

    test('HEAD だけの clone でも、行に投稿する', () {
      final calls = _lineComments([item], depth: 1).calls;
      expect(calls.single.$2, containsPair('line', 1));
    });

    test('行のない指標と、マージ結果で行がずれるファイルは、ファイルに投稿する', () {
      final wholeFile = _lineComments([
        {...item, 'line': null},
      ]).calls.single;
      final moved = _lineComments([item], isMoved: true).calls.single;
      for (final (_, sent) in [wholeFile, moved]) {
        expect(sent, containsPair('subject_type', 'file'));
      }
    });

    test('前回のコメントは、内容が違うときだけ更新する', () {
      List<(String, Map<String, Object?>)> calls(String login, String body) =>
          _lineComments(
            [item],
            comments: [
              {'id': 5, 'login': login, 'body': body},
            ],
          ).calls;
      const bot = 'github-actions[bot]';
      expect(calls(bot, '<!-- m -->\n$body'), isEmpty);
      final (target, sent) = calls(bot, '<!-- m -->\n古い').single;
      expect(target, 'PATCH repos/o/r/pulls/comments/5');
      expect(sent, {'body': '<!-- m -->\n$body'});
      expect(calls('someone', '<!-- m -->\n古い').single.$1, startsWith('POST'));
    });

    test('10件までで、権限がなくても 0 で終わる', () {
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

/// 偽の `gh` で line_comments.sh を、パッケージ `packages/x` に対して動かす。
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
    // 本物の GitHub と同じく、枝の先でないコミットも取得できるようにする。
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

  /// [from] から枝を切り、GitHub の `refs/pull/N/merge` と同じマージを `merged` に作る。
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

/// 偽の `gh` で comment.sh を動かす。[comments] が null なら、API がすべて失敗する。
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

/// 偽の `gh` を置いたディレクトリ。[comments] が null なら、API がすべて失敗する。
String _fakeGh({
  required List<Map<String, Object>>? comments,
  String rejectsLines = '',
}) {
  final directory = _temporary();
  if (comments != null) {
    // `--paginate` は、ページごとの配列をそのまま並べて出す。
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

/// 偽の `gh` が受け取った、メソッドと URL と本文。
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
    fail('$executable が ${result.exitCode}: ${result.stdout}${result.stderr}');
  }
  return '${result.stdout}';
}
