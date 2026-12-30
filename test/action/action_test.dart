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
    final clone = p.join(_temporary(), 'clone');
    _git(origin, [
      'clone',
      '-q',
      if (depth != null) '--depth=$depth',
      '--branch=$checkout',
      'file://$origin',
      clone,
    ]);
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
  final work = _temporary();
  final log = File(p.join(work, 'log'))..createSync();
  if (comments != null) {
    // `--paginate` は、ページごとの配列をそのまま並べて出す。
    File(p.join(work, 'pages')).writeAsStringSync(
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
  final gh = File(p.join(work, 'gh'))
    ..writeAsStringSync(r'''
#!/usr/bin/env bash
here=$(dirname "$0")
[[ -f $here/pages ]] || exit 1
if [[ $2 == --paginate ]]; then cat "$here/pages"; exit; fi
jq -c --arg target "$3 $4" '{target: $target, body}' >>"$here/log"
''');
  _run('chmod', ['+x', gh.path]);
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
      for (final line in log.readAsLinesSync())
        if (jsonDecode(line) case {
          'target': final String target,
          'body': final String body,
        })
          (target, body),
    ],
  );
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
