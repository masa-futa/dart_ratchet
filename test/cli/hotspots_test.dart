import 'dart:convert';
import 'dart:io';

import 'package:dart_ratchet/src/git/history.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support.dart';

/// Complexity 1 and 3.
const _simple = 'void f() {}\n';
const _branchy = 'void f(bool a, bool b) { if (a) {} if (b) {} }\n';

String _git(String directory, List<String> arguments, {String? date}) {
  final result = Process.runSync(
    'git',
    ['-c', 'commit.gpgsign=false', '-c', 'core.hooksPath=.none', ...arguments],
    workingDirectory: directory,
    environment: {
      ...gitEnvironment(Platform.environment),
      'GIT_AUTHOR_DATE': ?date,
      'GIT_COMMITTER_DATE': ?date,
    },
    includeParentEnvironment: false,
  );
  if (result.exitCode != 0) fail('git $arguments: ${result.stderr}');
  return result.stdout as String;
}

void _init(TestProject project) {
  _git(project.root.path, ['init', '-q', '-b', 'main']);
  _git(project.root.path, ['config', 'user.name', 'test']);
  _git(project.root.path, ['config', 'user.email', 'test@example.com']);
}

/// Writes [files] and commits them as one commit.
void _commit(
  TestProject project,
  Map<String, String> files, {
  String date = '2024-01-01T00:00:00Z',
}) {
  files.forEach(project.write);
  _git(project.root.path, ['add', '-A']);
  _git(project.root.path, ['commit', '-q', '-m', 'x'], date: date);
}

TestProject _repository([Map<String, String> files = const {}]) {
  final project = TestProject({});
  _init(project);
  if (files.isNotEmpty) _commit(project, files);
  return project;
}

Future<Map<String, Object?>> _json(
  TestProject project, [
  List<String> arguments = const [],
]) async {
  final result = await project.run(['hotspots', '--format=json', ...arguments]);
  expect(result.code, 0, reason: result.err);
  return jsonDecode(result.out) as Map<String, Object?>;
}

/// In the order file, changes, complexity, score.
Future<List<List<Object?>>> _hotspots(
  TestProject project, [
  List<String> arguments = const [],
]) async => [
  for (final h
      in ((await _json(project, arguments))['hotspots']! as List<Object?>)
          .cast<Map<String, Object?>>())
    [h['file'], h['changes'], h['complexity'], h['score']],
];

void main() {
  test('sorts by changes × total complexity, then by path', () async {
    final project = _repository({
      'lib/b.dart': _simple,
      'lib/a.dart': _simple,
      'lib/c.dart': '$_branchy${_simple.replaceFirst('f', 'g')}',
      'lib/d.dart': _simple,
    });
    for (var i = 0; i < 4; i++) {
      _commit(project, {'lib/d.dart': '// $i\n$_simple'});
    }
    expect(await _hotspots(project), [
      ['lib/d.dart', 5, 1, 5],
      ['lib/c.dart', 1, 4, 4],
      ['lib/a.dart', 1, 1, 1],
      ['lib/b.dart', 1, 1, 1],
    ]);
    expect(await _hotspots(project, ['--top=1']), [
      ['lib/d.dart', 5, 1, 5],
    ]);
  });

  test('shows 10 by default', () async {
    final project = _repository({
      for (var i = 0; i < 11; i++) 'lib/$i.dart': _simple,
    });
    expect(await _hotspots(project), hasLength(10));
  });

  test('format of the text and the JSON', () async {
    final project = _repository({
      'lib/a.dart': _branchy,
      'lib/a.g.dart': _branchy,
    });
    final text = await project.run(['hotspots']);
    expect(text.err, isEmpty);
    expect(
      text.out,
      '1. lib/a.dart: score 3 (1 change × total complexity 3)\n'
      '\n'
      'Measured 1 file (1 excluded) / Period: all history\n',
    );
    final json = await _json(project, ['--since=2024-01-01']);
    expect(json..remove('tool'), {
      'schemaVersion': 1,
      'files': 1,
      'excludedFiles': 1,
      'shallow': false,
      'since': '2024-01-01',
      'hotspots': [
        {'file': 'lib/a.dart', 'changes': 1, 'complexity': 3, 'score': 3},
      ],
    });
  });

  test('--output writes to a file', () async {
    final project = _repository({'lib/a.dart': _simple});
    final result = await project.run(['hotspots', '-o', 'out.txt']);
    expect(result.out, isEmpty);
    expect(project.read('out.txt'), contains('lib/a.dart'));
  });

  test('leaves out deleted files, files without commits and files without '
      'functions', () async {
    final project = _repository({
      'lib/old.dart': _simple,
      'lib/gone.dart': _simple,
      'lib/empty.dart': 'const x = 1;\n',
    });
    _git(project.root.path, ['mv', 'lib/old.dart', 'lib/new.dart']);
    project
      ..delete('lib/gone.dart')
      ..write('lib/untracked.dart', _simple);
    _git(project.root.path, ['add', '-u']);
    _git(project.root.path, ['commit', '-q', '-m', 'x']);
    // Does not include the commit from before the rename.
    expect(await _hotspots(project), [
      ['lib/new.dart', 1, 1, 1],
    ]);
  });

  test('counts commits on branches, but not merges', () async {
    final project = _repository({'lib/a.dart': _simple});
    final root = project.root.path;
    _git(root, ['checkout', '-q', '-b', 'side']);
    _commit(project, {'lib/a.dart': _branchy});
    _commit(project, {'lib/a.dart': _simple});
    _git(root, ['checkout', '-q', 'main']);
    _commit(project, {'lib/b.dart': _simple});
    _git(root, ['merge', '-q', '--no-ff', '-m', 'merge', 'side']);
    expect(await _hotspots(project), [
      ['lib/a.dart', 3, 1, 3],
      ['lib/b.dart', 1, 1, 1],
    ]);
  });

  test('file names with Japanese characters and spaces', () async {
    // "Screen list" in Japanese.
    const name = 'lib/\u753b\u9762 \u4e00\u89a7.dart';
    final project = _repository({name: _simple});
    expect(await _hotspots(project), [
      [name, 1, 1, 1],
    ]);
  });

  test('counts only what is below the root if it is a subdirectory of the '
      'repository', () async {
    final project = _repository({
      'lib/a.dart': _simple,
      'packages/x/lib/a.dart': _branchy,
    });
    _commit(project, {'lib/a.dart': _branchy});
    expect(await _hotspots(project, ['--root=packages/x']), [
      ['lib/a.dart', 1, 3, 3],
    ]);
  });

  test('--since starts at 00:00 UTC', () async {
    final project = _repository();
    _commit(project, {'lib/a.dart': _simple}, date: '2024-01-31T23:59:59Z');
    _commit(project, {'lib/a.dart': _branchy}, date: '2024-02-01T00:00:00Z');
    expect(await _hotspots(project, ['--since=2024-02-01']), [
      ['lib/a.dart', 1, 3, 3],
    ]);
    expect(await _hotspots(project, ['--since=2024-01-31']), [
      ['lib/a.dart', 2, 3, 6],
    ]);
    final none = await project.run(['hotspots', '--since=2024-02-02']);
    expect(none.code, 0);
    expect(none.out, startsWith('No changed files contain functions.\n'));
    expect(none.out, contains('Period: since 2024-02-02'));
  });

  test('--since also counts commits behind one with an old date', () async {
    final project = _repository();
    for (final (i, date) in [
      '2026-06-01',
      '2026-06-02',
      '2020-01-01',
      '2026-06-03',
    ].indexed) {
      _commit(project, {
        'lib/a.dart': '$_simple// $i',
      }, date: '${date}T00:00:00Z');
    }
    expect(await _hotspots(project, ['--since=2026-01-01']), [
      ['lib/a.dart', 3, 1, 3],
    ]);
  });

  test('reports files whose name Git does not have', () async {
    final project = _repository({'lib/a.dart': _simple})
      ..write('lib/new.dart', _simple);
    final result = await project.run(['hotspots']);
    expect(result.code, 0);
    expect(
      result.err,
      contains('Git has no file with the same name: lib/new.dart\n'),
    );
    _commit(project, {});
    expect((await project.run(['hotspots'])).err, isEmpty);
  });

  test(
    'does not read the config of a bare repository hidden among the measured '
    'files',
    () async {
      final project = TestProject({'lib/a.dart': _simple});
      _git(project.root.path, ['init', '-q', '--bare', '.']);
      final result = await project.run(['hotspots']);
      expect(result.code, 2);
      expect(result.err, contains('safe.bareRepository'));
    },
  );

  test('searches only the absolute paths in PATH', () {
    final project = TestProject({'bin/git': '', 'other/x': ''});
    final root = project.root.path;
    expect(findOnPath('git', '.::bin:$root/other', p.posix), isNull);
    expect(
      findOnPath('git', '$root/other:$root/bin', p.posix),
      '$root/bin/git',
    );
  }, testOn: '!windows');

  test('measures even if the metric is disabled or suppressed', () async {
    final project = _repository({
      'quality.yaml': 'metrics: {cyclomatic-complexity: false}',
      'lib/a.dart':
          '// quality:ignore cyclomatic-complexity -- reason\n$_branchy'
          '// quality:ignore malformed\n',
    });
    expect(await _hotspots(project), [
      ['lib/a.dart', 1, 3, 3],
    ]);
  });

  test("the user's git settings do not change the result", () async {
    final project = _repository({'lib/a.dart': _simple});
    for (final (key, value) in [
      ('log.showRoot', 'false'),
      ('log.showSignature', 'true'),
      ('color.ui', 'always'),
      ('format.pretty', 'fuller'),
      ('diff.orderFile', '/nonexistent'),
    ]) {
      _git(project.root.path, ['config', key, value]);
    }
    expect(await _hotspots(project), [
      ['lib/a.dart', 1, 1, 1],
    ]);
  });

  test('reports a shallow clone on stderr and keeps the JSON valid', () async {
    final origin = _repository({'lib/a.dart': _simple});
    _commit(origin, {'lib/a.dart': _branchy});
    final clone = TestProject({});
    _git(clone.root.path, [
      ...['clone', '-q', '--depth=1'],
      Uri.directory(origin.root.path).toString(),
      '.',
    ]);
    final result = await clone.run(['hotspots', '--format=json']);
    expect(result.code, 0);
    expect(result.err, contains('only part of the history was read'));
    expect(jsonDecode(result.out), containsPair('shallow', true));
  });

  test('is not affected by GIT_DIR from a hook', () async {
    final project = _repository({'lib/a.dart': _simple});
    final other = _repository({'lib/a.dart': _simple});
    _commit(other, {'lib/a.dart': _branchy});
    final result = Process.runSync(
      Platform.resolvedExecutable,
      [
        p.join('bin', 'dart_ratchet.dart'),
        'hotspots',
        '--root=${project.root.path}',
      ],
      environment: {
        'GIT_DIR': p.join(other.root.path, '.git'),
        'GIT_WORK_TREE': other.root.path,
      },
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    expect(result.exitCode, 0, reason: result.stderr as String);
    expect(result.stdout, contains('(1 change ×'));
  });

  group('gives 2', () {
    test('outside a Git repository', () async {
      final result = await TestProject({'lib/a.dart': _simple})
          .run(['hotspots']);
      expect(result.code, 2);
      expect(result.err, contains('cannot read the git history'));
      expect(result.out, isEmpty);
    });

    test('without any commits', () async {
      final project = _repository()..write('lib/a.dart', _simple);
      expect((await project.run(['hotspots'])).code, 2);
    });

    test('for mistakes in the config or the syntax', () async {
      final project = _repository({'lib/a.dart': 'void f( {}\n'});
      expect((await project.run(['hotspots'])).code, 2);
      project
        ..write('lib/a.dart', _simple)
        ..write('quality.yaml', 'unknown: 1');
      expect((await project.run(['hotspots'])).code, 2);
    });

    for (final argument in [
      '--top=0',
      '--top=x',
      '--since=yesterday',
      '--since=2024-1-1',
      '--since=2024-02-30',
      '--since=1969-12-31',
      '--since=2100-01-01',
      'lib',
    ]) {
      test(argument, () async {
        final project = _repository({'lib/a.dart': _simple});
        expect((await project.run(['hotspots', argument])).code, 2);
      });
    }
  });
}
