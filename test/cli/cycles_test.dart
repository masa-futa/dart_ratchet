import 'dart:convert';

import 'package:test/test.dart';

import '../support.dart';

Future<Map<String, Object?>> _json(
  Map<String, String> files, [
  List<String> arguments = const [],
]) async {
  final result = await TestProject(files)
      .run(['cycles', '--format=json', ...arguments]);
  expect(result.code, 0, reason: result.err);
  return jsonDecode(result.out) as Map<String, Object?>;
}

/// Every dependency inside a cycle, as `file > next: names`.
Future<List<String>> _dependencies(Map<String, String> files) async => [
  for (final cycle
      in ((await _json(files))['cycles']! as List<Object?>)
          .cast<Map<String, Object?>>())
    for (final d
        in (cycle['dependencies']! as List<Object?>)
            .cast<Map<String, Object?>>())
      '${d['file']} > ${d['next']}: ${(d['uses']! as List<Object?>).join(' ')}',
];

void main() {
  test('format of the text and the JSON', () async {
    final files = {
      // a uses b and c, which both use a. d only leads into the cycle.
      'lib/a.dart':
          "import 'b.dart';\nimport 'c.dart';\n"
          'class A { B? b; C? c; C2? c2; C3? c3; C4? c4; }\n',
      'lib/b.dart': "import 'a.dart';\nclass B { A? a; }\n",
      'lib/c.dart':
          "import 'a.dart';\n"
          'class C { A? a; }\nclass C2 {}\nclass C3 {}\nclass C4 {}\n',
      'lib/d.dart': "import 'a.dart';\nclass D { A? a; }\n",
      // A second cycle, longer but with as many files.
      'lib/x/1.dart': "import '2.dart';\nclass X1 { X2? x; }\n",
      'lib/x/2.dart': "import '3.dart';\nclass X2 { X3? x; }\n",
      'lib/x/3.dart': "import '1.dart';\nclass X3 { X1? x; }\n",
      'lib/x/1.g.dart': "import '1.dart';\n",
    };
    final text = await TestProject(files).run(['cycles']);
    expect(text.err, isEmpty);
    expect(text.out, '''
1. 3 files, 2 loops
   lib/a.dart uses B
   → lib/b.dart uses A
   → lib/a.dart

   lib/a.dart uses C, C2, C3 and 1 more
   → lib/c.dart uses A
   → lib/a.dart

2. 3 files, 1 loop
   lib/x/1.dart uses X2
   → lib/x/2.dart uses X3
   → lib/x/3.dart uses X1
   → lib/x/1.dart

Measured 7 files (1 excluded) / 2 cycles
''');
    expect((await _json(files, ['--top=1']))..remove('tool'), {
      'schemaVersion': 1,
      'files': 7,
      'excludedFiles': 1,
      'cycleCount': 2,
      'cycles': [
        {
          'files': ['lib/a.dart', 'lib/b.dart', 'lib/c.dart'],
          'dependencies': [
            {
              'file': 'lib/a.dart',
              'next': 'lib/b.dart',
              'uses': ['B'],
            },
            {
              'file': 'lib/a.dart',
              'next': 'lib/c.dart',
              'uses': ['C', 'C2', 'C3', 'C4'],
            },
            {
              'file': 'lib/b.dart',
              'next': 'lib/a.dart',
              'uses': ['A'],
            },
            {
              'file': 'lib/c.dart',
              'next': 'lib/a.dart',
              'uses': ['A'],
            },
          ],
          'loops': [
            ['lib/a.dart', 'lib/b.dart'],
            ['lib/a.dart', 'lib/c.dart'],
          ],
        },
      ],
    });
  });

  test('says so if there is no cycle', () async {
    final result = await TestProject({'lib/a.dart': ''}).run(['cycles']);
    expect(result.code, 0);
    expect(
      result.out,
      'No files depend on each other in a circle.\n'
      '\n'
      'Measured 1 file (0 excluded) / 0 cycles\n',
    );
  });

  test('shows 5 loops of a cycle, and all of them in the JSON', () async {
    final files = {
      'lib/a.dart': [
        for (var i = 0; i < 7; i++) "import 'b$i.dart';\n",
        'class A {${[for (var i = 0; i < 7; i++) 'B$i? b$i;'].join()}}\n',
      ].join(),
      for (var i = 0; i < 7; i++)
        'lib/b$i.dart': "import 'a.dart';\nclass B$i { A? a; }\n",
    };
    final text = (await TestProject(files).run(['cycles'])).out;
    expect(text, startsWith('1. 8 files, 7 loops\n'));
    expect(text, contains('lib/b4.dart uses A'));
    expect(text, isNot(contains('lib/b5.dart')));
    expect(text, contains('\n   and 2 more loops\n'));
    final cycle =
        ((await _json(files))['cycles']! as List<Object?>).single!
            as Map<String, Object?>;
    expect(cycle['loops'], hasLength(7));
  });

  test('says how many files the loops pass through', () async {
    // The shortest loop is a > b. Without it, c no longer leads back.
    final text = (await TestProject({
      'lib/a.dart': "import 'b.dart';\nclass A { B? b; }\n",
      'lib/b.dart':
          "import 'a.dart';\nimport 'c.dart';\nclass B { A? a; C? c; }\n",
      'lib/c.dart': "import 'a.dart';\nclass C { A? a; }\n",
    }).run(['cycles'])).out;
    expect(text, startsWith('1. 3 files, 1 loop through 2 of them\n'));
  });

  group('a dependency', () {
    const back = "import 'a.dart';\nclass B { A? a; }\nvoid helper() {}\n";

    for (final (reason, source) in [
      ('a doc comment', "import 'b.dart';\n/// See [B].\nclass A {}\n"),
      ('an unused import', "import 'b.dart';\nclass A {}\n"),
      ('a name in show', "import 'b.dart' show B;\nclass A {}\n"),
      (
        'a name that show leaves out',
        "import 'b.dart' show B;\nclass A { void f() => helper(); }\n",
      ),
      (
        'a name that hide leaves out',
        "import 'b.dart' hide helper;\nclass A { void f() => helper(); }\n",
      ),
      ('an export', "export 'b.dart';\nclass A { B? b; }\n"),
      (
        'its own declaration',
        "import 'b.dart';\nclass A {}\nvoid helper() {}\n",
      ),
      (
        'its own declaration, despite a prefix',
        "import 'b.dart' as b;\nclass A {}\nvoid helper() {}\n",
      ),
      ('a private name', "import 'b.dart';\nclass A { int get _x => 1; }\n"),
    ]) {
      test('is not $reason', () async {
        expect(
          await _dependencies({
            'lib/a.dart': source,
            'lib/b.dart': '${back}const _x = 1;\n',
          }),
          isEmpty,
        );
      });
    }

    for (final (reason, source, name) in [
      ('a name in the code', "import 'b.dart';\nclass A { B? b; }\n", 'B'),
      ('a name in an annotation', "import 'b.dart';\n@B()\nclass A {}\n", 'B'),
      (
        'a name after a prefix, even if declared here too',
        "import 'b.dart' as b;\nclass A {}\nvoid helper() => b.helper();\n",
        'helper',
      ),
      (
        'a branch of a conditional import',
        "import 'c.dart' if (dart.library.io) 'b.dart';\n"
            'class A { B? b; }\n',
        'B',
      ),
    ]) {
      test('is $reason', () async {
        expect(
          await _dependencies({
            'lib/a.dart': source,
            'lib/b.dart': back,
            'lib/c.dart': '',
          }),
          ['lib/a.dart > lib/b.dart: $name', 'lib/b.dart > lib/a.dart: A'],
        );
      });
    }

    test('goes through exports, with their show and hide', () async {
      Future<List<String>> through(String export, [String more = '']) =>
          _dependencies({
            'lib/a.dart': "import 'x.dart';\nclass A { B? b; }\n",
            // Exports in a circle.
            'lib/x.dart': "export 'y.dart';\n$more",
            'lib/y.dart': "export 'x.dart';\nexport 'b.dart'$export;\n",
            'lib/b.dart': back,
          });
      const cycle = [
        'lib/a.dart > lib/b.dart: B',
        'lib/b.dart > lib/a.dart: A',
      ];
      expect(await through(''), cycle);
      expect(await through(' show B'), cycle);
      expect(await through(' hide helper'), cycle);
      expect(await through(' show helper'), isEmpty);
      expect(await through(' hide B'), isEmpty);
      // The file in between declares something itself.
      expect(await through('', 'const version = 1;\n'), cycle);
    });

    test('is the use of a member of an extension', () async {
      Future<List<String>> with_(String combinator) => _dependencies({
        'lib/a.dart':
            "import 'b.dart'$combinator;\nclass A { int f() => 1.twice; }\n",
        'lib/b.dart':
            "import 'a.dart';\nextension Twice on int {\n"
            '  int get twice => A().hashCode;\n}\n',
      });
      const cycle = [
        'lib/a.dart > lib/b.dart: twice',
        'lib/b.dart > lib/a.dart: A',
      ];
      expect(await with_(''), cycle);
      expect(await with_(' show Twice'), cycle);
      expect(await with_(' hide Twice'), isEmpty);
    });

    test(
      'is the use of a member that shares its name with a declaration here',
      () async {
        expect(
          await _dependencies({
            'lib/a.dart':
                "import 'b.dart' as b;\nclass A {}\n"
                'String text(DateTime d) => d.text();\n',
            'lib/b.dart':
                "import 'a.dart';\nextension X on DateTime {\n"
                "  String text() => '\${A()}';\n}\n",
          }),
          // Names are compared as text, so b.dart seems to use text too.
          ['lib/a.dart > lib/b.dart: text', 'lib/b.dart > lib/a.dart: A text'],
        );
      },
    );

    test('is not a class that shares its name with a used extension', () async {
      expect(
        await _dependencies({
          'lib/a.dart':
              "import 'b.dart';\nimport 'c.dart';\n"
              'class A { final x = 1.twice; }\n',
          'lib/b.dart': "import 'a.dart';\nclass Twice { A? a; }\n",
          'lib/c.dart':
              'extension Twice on int { int get twice => this * 2; }\n',
        }),
        isEmpty,
      );
    });

    test('needs the prefix of its own import', () async {
      expect(
        await _dependencies({
          'lib/a.dart':
              "import 'b.dart' as b;\nimport 'c.dart' as c;\n"
              'class A { final x = c.helper(); }\n',
          'lib/b.dart': back,
          'lib/c.dart': 'void helper() {}\n',
        }),
        isEmpty,
      );
    });

    test('is found among many exports in time', () async {
      const levels = 24;
      expect(
        await _dependencies({
          'lib/a.dart': "import 'x0_0.dart';\nclass A { B? b; }\n",
          // Each level doubles the ways to b.dart.
          for (var i = 0; i < levels; i++)
            for (final side in [0, 1])
              'lib/x${i}_$side.dart': i == levels - 1
                  ? "export 'b.dart';\n"
                  : "export 'x${i + 1}_0.dart' hide h${i}_$side;\n"
                        "export 'x${i + 1}_1.dart' hide g${i}_$side;\n",
          'lib/b.dart': back,
        }),
        ['lib/a.dart > lib/b.dart: B', 'lib/b.dart > lib/a.dart: A'],
      );
    }, timeout: const Timeout(Duration(seconds: 10)));

    test('belongs to the library if it is in a part', () async {
      expect(
        await _dependencies({
          'lib/a.dart': "import 'b.dart';\npart 'src/a2.dart';\n",
          'lib/src/a2.dart': "part of '../a.dart';\nclass A { B? b; }\n",
          'lib/b.dart': back,
        }),
        ['lib/a.dart > lib/b.dart: B', 'lib/b.dart > lib/a.dart: A'],
      );
    });

    test('is a name from a generated part', () async {
      expect(
        await _dependencies({
          'lib/a.dart': "import 'b.dart';\nclass A { Made? b; }\n",
          'lib/b.dart':
              "import 'a.dart';\npart 'b.g.dart';\nclass B { A? a; }\n",
          'lib/b.g.dart': "part of 'b.dart';\nclass Made {}\n",
        }),
        ['lib/a.dart > lib/b.dart: Made', 'lib/b.dart > lib/a.dart: A'],
      );
    });

    test('is not one between a library and its part', () async {
      expect(
        await _dependencies({
          'lib/a.dart': "part 'b.dart';\nclass A { B? b; }\n",
          'lib/b.dart': "part of 'a.dart';\nclass B { A? a; }\n",
        }),
        isEmpty,
      );
    });
  });

  test('is the same on every run, and --output writes to a file', () async {
    final project = TestProject({
      'lib/a.dart': "import 'b.dart';\nclass A { B? b; }\n",
      'lib/b.dart': "import 'a.dart';\nclass B { A? a; }\n",
    });
    final first = await project.run(['cycles']);
    expect((await project.run(['cycles'])).out, first.out);
    final result = await project.run(['cycles', '-o', 'out.txt']);
    expect(result.out, isEmpty);
    expect(project.read('out.txt'), first.out);
  });

  test('a file name cannot start a line of its own', () async {
    final result = await TestProject({
      'lib/a\n::error::.dart': "import 'b.dart';\nclass A { B? b; }\n",
      'lib/b.dart': "import './a%0A::error::.dart';\nclass B { A? a; }\n",
    }).run(['cycles']);
    expect(result.out, contains(r'lib/a\u000a::error::.dart uses B'));
    expect(result.out, isNot(contains('\n::')));
  }, testOn: '!windows');

  group('gives 2', () {
    for (final argument in ['--top=0', '--top=x', 'lib']) {
      test(argument, () async {
        final project = TestProject({'lib/a.dart': ''});
        expect((await project.run(['cycles', argument])).code, 2);
      });
    }

    test('for mistakes in the config or the syntax, or no files', () async {
      for (final files in [
        {'lib/a.dart': 'void f( {}\n'},
        {'lib/a.dart': '', 'quality.yaml': 'unknown: 1'},
        <String, String>{},
      ]) {
        final result = await TestProject(files).run(['cycles']);
        expect(result.code, 2);
        expect(result.out, isEmpty);
      }
    });
  });
}
