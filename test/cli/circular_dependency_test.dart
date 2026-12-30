import 'dart:convert';

import 'package:test/test.dart';

import '../support.dart';

const _on = 'metrics: {circular-dependency: true}';
const _a = "import 'b.dart';\nclass A { B? b; }\n";
const _b = 'class B {}\nvoid f() {}\n';
const _bUsesA = "import 'a.dart';\nclass B { A? a; }\nvoid f() {}\n";
const _notJudged = 'Not judged: circular-dependency';
const _way = 'lib/b.dart → lib/a.dart (A) → lib/b.dart (B)';

void main() {
  /// Writes a base report, applies [change], and checks against the report.
  Future<({int code, String out, String err})> check(
    TestProject project,
    Map<String, String> change, {
    List<String> base = const [],
    List<String> arguments = const [],
  }) async {
    final measured = await project.run([
      'check',
      '--no-baseline',
      '--allow-empty',
      '--format',
      'json',
      '--output',
      'base.json',
      ...base,
    ]);
    expect(measured.code, 0, reason: measured.err);
    change.forEach(project.write);
    return project.run(['check', '--base-report', 'base.json', ...arguments]);
  }

  TestProject project([Map<String, String> files = const {}]) => TestProject({
    'quality.yaml': _on,
    'lib/a.dart': _a,
    'lib/b.dart': _b,
    ...files,
  });

  test('warns about a new cycle and shows the way around', () async {
    final result = await check(project(), {'lib/b.dart': _bUsesA});
    expect(result.code, 0);
    expect(
      result.out,
      contains(
        'warning lib/b.dart:1: Files in a circular dependency 2, '
        'reference 0 [circular-dependency]\n    $_way\n',
      ),
    );
    expect(result.out, isNot(contains(_notJudged)));
  });

  test('sorts the findings with the others and gives their status', () async {
    const long = 'void g(int a, int b, int c, int d, int e, int f) {}\n';
    final result = await check(
      project({
        'lib/c.dart': "import 'a.dart';\nclass C { A? a; }\n",
        'lib/z.dart': "import 'y.dart';\nclass Z { Y? y; }\n",
        'lib/y.dart': "import 'z.dart';\nclass Y { Z? z; }\n",
        'lib/x.dart': "import 'y.dart';\nclass X { Y? y; }\n",
      }),
      {
        'lib/b.dart': _bUsesA,
        'lib/c.dart': "import 'a.dart';\nclass C { A? a; }\n$long",
        'lib/y.dart':
            "import 'x.dart';\nimport 'z.dart';\nclass Y { Z? z; X? x; }\n",
      },
      arguments: ['--format', 'json'],
    );
    expect(
      [
        for (final finding
            in ((jsonDecode(result.out) as Map)['findings'] as List)
                .cast<Map<String, Object?>>())
          '${finding['file']} ${finding['metric']} ${finding['status']}',
      ],
      [
        'lib/b.dart circular-dependency new',
        'lib/c.dart parameter-count new',
        'lib/y.dart circular-dependency worsened',
      ],
    );
  });

  test('keeps a file name with a line break on one line', () async {
    final result = await check(
      project({
        'lib/a.dart': "import './b%0A::error::x.dart';\nclass A { B? b; }\n",
        'lib/b\n::error::x.dart': _b,
      }),
      {'lib/b\n::error::x.dart': _bUsesA},
    );
    expect(result.out, contains('1 warning,'));
    expect(result.out, isNot(contains('\n::error')));
  });

  test('fails with severity error', () async {
    final result = await check(
      project({
        'quality.yaml': 'metrics: {circular-dependency: {severity: error}}',
      }),
      {'lib/b.dart': _bUsesA},
    );
    expect(result.code, 1);
  });

  test('is off by default, and then the JSON has no dependencies', () async {
    final result = await check(
      project({'quality.yaml': ''}),
      {'lib/b.dart': _bUsesA},
      arguments: ['--format', 'json'],
    );
    expect(result.out, isNot(contains('"dependencies"')));
    expect((jsonDecode(result.out) as Map)['findings'], isEmpty);
  });

  test('says so if there is nothing to compare with', () async {
    final cyclic = project({'lib/b.dart': _bUsesA});
    expect((await cyclic.run(['check'])).out, contains(_notJudged));
    final result = await check(
      project(),
      {'lib/b.dart': _bUsesA},
      base: ['--disable', 'circular-dependency'],
    );
    expect(result.out, contains('0 warnings'));
    expect(result.out, contains(_notJudged));
  });

  test('compares with the base report even if there is a baseline', () async {
    final p = project();
    await p.run(['baseline']);
    expect(p.read('quality_baseline.json'), contains('"entries": []'));
    expect((await p.run(['check'])).out, contains(_notJudged));
    final result = await check(p, {'lib/b.dart': _bUsesA});
    expect(result.out, contains(_way));
  });

  test('is off when only some paths are measured', () async {
    final p = project({'lib/b.dart': _bUsesA});
    final result = await p.run(['check', 'lib/a.dart']);
    expect(result.code, 0);
    expect(result.out, contains('lcom4, circular-dependency /'));
    expect(result.out, isNot(contains(_notJudged)));
    final only = await p.run([
      'check',
      '--only',
      'circular-dependency',
      'lib/a.dart',
    ]);
    expect(only.code, 2);
    expect(only.err, contains('circular-dependency takes no paths'));
  });

  test('treats everything as new if the base has no files', () async {
    final result = await check(TestProject({'quality.yaml': _on}), {
      'lib/a.dart': _a,
      'lib/b.dart': "import 'c.dart';\nclass B { C? c; }\n",
      'lib/c.dart': "import 'a.dart';\nclass C { A? a; }\n",
    });
    expect(result.out, contains('Files in a circular dependency 3'));
    expect(
      result.out,
      contains('    Other new dependencies in the cycle: 2\n'),
    );
  });

  test('ignores names in generated parts, which the base may lack', () async {
    final p = project({
      'lib/a.dart': "import 'b.dart';\npart 'a.g.dart';\nclass A { B? b; }\n",
      'lib/b.dart': "import 'a.dart';\nclass B { Generated? g; }\n",
    });
    final result = await check(p, {
      'lib/a.g.dart': "part of 'a.dart';\nclass Generated {}\n",
    });
    expect(result.out, contains('0 warnings'));
  });

  test('knows a part that becomes a library', () async {
    final p = project({
      'lib/a.dart': "part 'b.dart';\nclass A { B? b; }\n",
      'lib/b.dart': "part of 'a.dart';\nclass B {}\n",
    });
    final result = await check(p, {'lib/a.dart': _a, 'lib/b.dart': _bUsesA});
    expect(result.out, contains('1 warning,'));
  });

  test('shows at most 3 names for each step', () async {
    final result = await check(
      project({
        'lib/a.dart': "import 'b.dart';\nclass A { B? b; C? c; D? d; E? e; }\n",
        'lib/b.dart': 'class B {}\nclass C {}\nclass D {}\nclass E {}\n',
      }),
      {
        'lib/b.dart':
            "import 'a.dart';\nclass B { A? a; }\nclass C {}\nclass D {}\n"
            'class E {}\n',
      },
    );
    expect(result.out, contains('→ lib/b.dart (B, C, D, 1 more)'));
  });

  test('cannot be suppressed', () async {
    final result = await project({
      'lib/a.dart': '// quality:ignore circular-dependency -- why\n$_a',
    }).run(['check']);
    expect(result.code, 2);
    expect(
      result.err,
      contains('lib/a.dart:1: circular-dependency cannot be suppressed'),
    );
  });

  test('the summary shows the finding, or that it was not judged', () async {
    final p = project();
    await check(
      p,
      {'lib/b.dart': _bUsesA},
      arguments: ['--format', 'json', '--output', 'now.json'],
    );
    final result = await p.run(['report', '--input', 'now.json']);
    expect(
      result.out,
      contains(
        '- `lib/b.dart`: Files in a circular dependency increased by 2 (0 → 2)',
      ),
    );
    expect(result.out, contains('- `lib/b.dart`: `$_way`'));
    expect(result.out, isNot(contains(_notJudged)));

    await p.run(['check', '--format', 'json', '--output', 'alone.json']);
    final alone = await p.run(['report', '--input', 'alone.json']);
    expect(alone.out, contains(_notJudged));
  });
}
