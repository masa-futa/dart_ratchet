import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support.dart';

Future<Map<String, Object?>> _json(
  TestProject project, [
  List<String> arguments = const [],
]) async {
  final result = await project.run(['modules', '--format=json', ...arguments]);
  expect(result.code, 0, reason: result.err);
  return jsonDecode(result.out) as Map<String, Object?>;
}

/// Users and dependencies by module, in the order they are listed.
Future<Map<String, (Object?, Object?)>> _modules(
  Map<String, String> files, [
  List<String> arguments = const [],
]) async => {
  for (final m
      in ((await _json(TestProject(files), arguments))['modules']!
              as List<Object?>)
          .cast<Map<String, Object?>>())
    m['module']! as String: (m['users'], m['dependencies']),
};

void main() {
  test('values worked out by hand', () async {
    final project = TestProject({
      // Used by 3 files and uses 1: I = 1/4. 1 of 2 types is abstract: A = 1/2.
      'lib/model/a.dart': "import '../base/base.dart';\nabstract class A {}\n",
      'lib/model/b.dart': 'enum B { x }\n',
      'lib/base/base.dart': 'typedef Base = int;\n',
      'lib/ui/one.dart': "import '../model/a.dart';\nclass One {}\n",
      'lib/ui/two.dart':
          "import '../model/a.dart';\nimport '../model/b.dart';\n"
          "import 'one.dart';\nvoid two() {}\n",
      'lib/main.dart': "import 'model/b.dart';\nvoid main() {}\n",
      'lib/main.g.dart': "import 'ui/one.dart';\n",
    });
    expect((await _json(project))..remove('tool'), {
      'schemaVersion': 1,
      'files': 6,
      'excludedFiles': 1,
      'moduleCount': 4,
      'reExportOnly': 0,
      'modules': [
        {
          'module': 'lib/model',
          'files': 2,
          'users': 3,
          'dependencies': 1,
          'types': 2,
          'abstractTypes': 1,
          'instability': 0.25,
          'abstractness': 0.5,
          'distance': 0.25,
        },
        {
          'module': 'lib/base',
          'files': 1,
          'users': 1,
          'dependencies': 0,
          'types': 0,
          'abstractTypes': 0,
          'instability': 0.0,
          'abstractness': null,
          'distance': null,
        },
        {
          'module': 'lib',
          'files': 1,
          'users': 0,
          'dependencies': 1,
          'types': 0,
          'abstractTypes': 0,
          'instability': 1.0,
          'abstractness': null,
          'distance': null,
        },
        {
          'module': 'lib/ui',
          'files': 2,
          'users': 0,
          'dependencies': 2,
          'types': 1,
          'abstractTypes': 0,
          'instability': 1.0,
          'abstractness': 0.0,
          'distance': 0.0,
        },
      ],
    });
    final text = await project.run(['modules', '--top=2']);
    expect(text.err, isEmpty);
    expect(
      text.out,
      '1. lib/model: 3 users × 1 dependency '
      '(instability 0.25, abstractness 0.50, distance 0.25)\n'
      '2. lib/base: 1 user × 0 dependencies '
      '(instability 0.00, abstractness n/a, distance n/a)\n'
      '\n'
      'Measured 6 files (1 excluded) / 4 modules (0 more only re-export)\n',
    );
    expect((await project.run(['modules', '--top=2'])).out, text.out);
  });

  test('a module without dependencies has no instability', () async {
    final result = await TestProject({'lib/a.dart': 'class A {}\n'})
        .run(['modules']);
    expect(
      result.out,
      startsWith(
        '1. lib: 0 users × 0 dependencies '
        '(instability n/a, abstractness 0.00, distance n/a)\n',
      ),
    );
  });

  test('counts abstract and sealed classes among all types', () async {
    final json = await _json(
      TestProject({
        'lib/a.dart': '''
abstract class A {}
sealed class B {}
abstract interface class C {}
abstract class D = A with M;
interface class E {}
class F = A with M;
mixin M {}
enum G { x }
extension type H(int i) {}
extension on int {}
typedef I = int;
void f() {}
''',
      }),
    );
    final module = (json['modules']! as List<Object?>).single;
    expect(module, containsPair('types', 9));
    expect(module, containsPair('abstractTypes', 4));
    expect(module, containsPair('abstractness', 0.4444));
  });

  test('counts each file once, however it is written', () async {
    expect(
      await _modules({
        'lib/a/a.dart':
            "import '../b/b.dart';\nimport '../b/b.dart' as b;\n"
            "export '../b/./b.dart' show b;\nimport 'dart:io';\n"
            "import 'package:other/b.dart';\nimport '../b/none.dart';\n"
            "import 'a.dart';\nimport 'a2.dart';\nvoid a() {}\n",
        'lib/a/a2.dart': '',
        'lib/b/b.dart': 'void b() {}\n',
      }),
      {'lib/b': (1, 0), 'lib/a': (0, 1)},
    );
  });

  test('counts every branch of a conditional import', () async {
    expect(
      await _modules({
        'lib/a.dart':
            "import 'b/stub.dart'\n"
            "    if (dart.library.io) 'b/io.dart'\n"
            "    if (dart.library.js_interop) 'c/web.dart';\nvoid a() {}\n",
        'lib/b/stub.dart': '',
        'lib/b/io.dart': '',
        'lib/c/web.dart': '',
      }),
      {'lib/b': (1, 0), 'lib/c': (1, 0), 'lib': (0, 3)},
    );
  });

  test('modules that use each other', () async {
    expect(
      await _modules({
        'lib/a/a.dart': "import '../b/b.dart';\nvoid a() {}\n",
        'lib/b/b.dart': "import '../a/a.dart';\nvoid b() {}\n",
      }),
      {'lib/a': (1, 1), 'lib/b': (1, 1)},
    );
  });

  group('files that only re-export', () {
    const source = "import '../b.dart';\nvoid a() => use();\n";

    test('lead to the files that declare the names used', () async {
      for (final library in ['', 'library;\n', 'library b;\n']) {
        final project = TestProject({
          'lib/a/a.dart': source,
          'lib/b.dart': "${library}export 'inner.dart';\nexport 'd/d.dart';\n",
          // Exports in a circle.
          'lib/inner.dart': "export 'c/c.dart';\nexport 'b.dart';\n",
          'lib/c/c.dart': 'void use() {}\n',
          'lib/d/d.dart': 'void unused() {}\n',
        });
        final json = await _json(project);
        expect(json, containsPair('reExportOnly', 1));
        expect(json, containsPair('moduleCount', 3));
        expect((await project.run(['modules'])).out, contains('(1 more only'));
      }
      expect(
        await _modules({
          'lib/a/a.dart': source,
          'lib/b.dart': "export 'inner.dart';\nexport 'd/d.dart';\n",
          'lib/inner.dart': "export 'c/c.dart';\nexport 'b.dart';\n",
          'lib/c/c.dart': 'void use() {}\n',
          'lib/d/d.dart': 'void unused() {}\n',
        }),
        {'lib/c': (1, 0), 'lib/a': (0, 1), 'lib/d': (0, 0)},
      );
    });

    for (final (kind, declaration) in [
      ('a class', 'class use {}'),
      ('an enum', 'enum use { x }'),
      ('a mixin', 'mixin use {}'),
      ('an extension type', 'extension type use(int i) {}'),
      ('a class alias', 'class use = Object with M;'),
      ('a typedef', 'typedef use = int;'),
      ('an old typedef', 'typedef void use();'),
      ('a getter', 'int get use => 1;'),
      ('a variable', 'const x = 1, use = 1;'),
      ('a member of an extension', 'extension E on int { void use() {} }'),
    ]) {
      test('recognize the use of $kind', () async {
        expect(
          await _modules({
            'lib/a/a.dart': source,
            'lib/b.dart': "export 'c/c.dart';\n",
            'lib/c/c.dart': '$declaration\n',
          }),
          {'lib/c': (1, 0), 'lib/a': (0, 1)},
        );
      });
    }

    test('are not a dependency if they lead back to the module', () async {
      expect(
        await _modules({
          'lib/b.dart': "export 'b/a.dart';\nexport 'b/c.dart';\n",
          'lib/b/a.dart': source,
          'lib/b/c.dart': 'void use() {}\n',
        }),
        {'lib/b': (0, 0)},
      );
    });

    for (final code in [
      '/// Comment.\nvoid a() => use();\n',
      '/// Comment.\n@use\nvoid a() {}\n',
      '@use\n/// Comment.\nvoid a() {}\n',
      'void b() {}\n/** Comment. */\nclass A extends use {}\n',
    ]) {
      test('recognize the use in ${jsonEncode(code)}', () async {
        expect(
          await _modules({
            'lib/a/a.dart': "import '../b.dart';\n$code",
            'lib/b.dart': "export 'c/c.dart';\n",
            'lib/c/c.dart': 'class use {}\n',
          }),
          {'lib/c': (1, 0), 'lib/a': (0, 1)},
        );
      });
    }

    test('lead on through files that also have declarations', () async {
      expect(
        await _modules({
          'lib/a/a.dart': source,
          'lib/b.dart': "export 'm/m.dart';\n",
          'lib/m/m.dart': "export '../c/c.dart';\nconst version = 1;\n",
          'lib/c/c.dart': 'void use() {}\n',
        }),
        {'lib/c': (2, 0), 'lib/a': (0, 1), 'lib/m': (0, 1)},
      );
    });

    test('are a dependency of a file that exports them', () async {
      for (final (show, d) in [('', 1), (' show use', 0)]) {
        expect(
          await _modules({
            'lib/a/a.dart': "export '../b.dart'$show;\nclass A {}\n",
            'lib/b.dart': "export 'c/c.dart';\nexport 'd/d.dart';\n",
            'lib/c/c.dart': 'void use() {}\n',
            'lib/d/d.dart': 'void other() {}\n',
          }),
          {'lib/c': (1, 0), 'lib/d': (d, 0), 'lib/a': (0, 1)},
        );
      }
    });

    test('recognize names declared in a generated part', () async {
      expect(
        await _modules({
          'lib/a/a.dart': source,
          'lib/b.dart': "export 'c/c.dart';\n",
          'lib/c/c.dart': "part 'c.g.dart';\npart 'bad.g.dart';\n",
          'lib/c/c.g.dart': "part of 'c.dart';\nvoid use() {}\n",
          'lib/c/bad.g.dart': 'void f( {}\n',
        }),
        {'lib/c': (1, 0), 'lib/a': (0, 1)},
      );
    });

    for (final (reason, import, declaration) in [
      ('is private', '', 'void _own() {}'),
      ('is in an unnamed extension', '', 'extension on int { void use() {} }'),
      ('is in a private one', '', 'extension _E on int { void use() {} }'),
      ('is only hidden', ' hide other', 'void other() {}'),
      ('is only a keyword', ' show none', 'void show() {}'),
    ]) {
      test('do not count a name that $reason', () async {
        expect(
          await _modules({
            'lib/a/a.dart':
                "import '../b.dart'$import;\n"
                'void a() { use(); _own(); }\nvoid _own() {}\n',
            'lib/b.dart': "export 'c/c.dart';\n",
            'lib/c/c.dart': '$declaration\n',
          }),
          {'lib/a': (0, 0), 'lib/c': (0, 0)},
        );
      });
    }

    test(
      'empty files and files with declarations are not among them',
      () async {
        expect(
          await _modules({
            'lib/a/a.dart': '',
            'lib/b/b.dart': "export '../c/c.dart';\nvoid b() {}\n",
            'lib/c/c.dart': '',
          }),
          {'lib/c': (1, 0), 'lib/b': (0, 1), 'lib/a': (0, 0)},
        );
      },
    );

    test('says so if there is nothing else', () async {
      final result = await TestProject({
        'lib/a.dart': "export 'package:x/x.dart';\n",
      }).run(['modules']);
      expect(result.code, 0);
      expect(result.out, startsWith('Every module only re-exports.\n'));
    });
  });

  test('parts belong to the module of their library', () async {
    final json = await _json(
      TestProject({
        'lib/a/a.dart': "import '../b.dart';\npart 'src/one.dart';\n",
        'lib/a/src/one.dart': "part of '../a.dart';\nclass One extends C {}\n",
        'lib/b.dart': "export 'c/c.dart';\n",
        'lib/c/c.dart': "part 'two.dart';\n",
        'lib/c/two.dart': "part of 'c.dart';\nclass C {}\n",
      }),
    );
    expect(
      [
        for (final m
            in (json['modules']! as List<Object?>).cast<Map<String, Object?>>())
          [m['module'], m['files'], m['users'], m['dependencies'], m['types']],
      ],
      [
        ['lib/c', 2, 1, 0, 1],
        ['lib/a', 2, 0, 1, 1],
      ],
    );
  });

  group('package: URIs', () {
    const paths = 'paths: [bin, lib, packages]\n';

    test('resolve to the packages below the root', () async {
      expect(
        await _modules({
          'quality.yaml': paths,
          'pubspec.yaml': 'name: app\n',
          'bin/main.dart':
              "import 'package:app/a.dart';\nimport 'package:x/src/x.dart';\n"
              "import 'package:broken/b.dart';\nimport 'package:none/n.dart';\n"
              'void main() {}\n',
          'lib/a.dart': 'void a() {}\n',
          'packages/x/pubspec.yaml': 'name: x\n',
          'packages/x/lib/src/x.dart': 'void x() {}\n',
          'packages/broken/pubspec.yaml': 'name: [\n',
          'packages/broken/lib/b.dart': 'void b() {}\n',
        }),
        {
          'lib': (1, 0),
          'packages/x/lib/src': (1, 0),
          'bin': (0, 2),
          'packages/broken/lib': (0, 0),
        },
      );
    });

    test('ignore a pubspec that is not valid UTF-8', () async {
      final project = TestProject({'lib/a.dart': 'void a() {}\n'});
      File(p.join(project.root.path, 'pubspec.yaml')).writeAsBytesSync([255]);
      expect((await project.run(['modules'])).code, 0);
      expect((await project.run(['check'])).code, 0);
    });

    test('prefer the own package if several share a name', () async {
      expect(
        await _modules({
          'quality.yaml': 'paths: [packages]\n',
          for (final name in ['one', 'two']) ...{
            'packages/$name/pubspec.yaml': 'name: example\n',
            'packages/$name/lib/a.dart': 'void a() {}\n',
            'packages/$name/bin/main.dart':
                "import 'package:example/a.dart';\nvoid main() {}\n",
          },
          'packages/three/pubspec.yaml': 'name: three\n',
          'packages/three/lib/b.dart':
              "import 'package:example/a.dart';\nvoid b() {}\n",
        }),
        {
          'packages/one/lib': (1, 0),
          'packages/two/lib': (1, 0),
          'packages/one/bin': (0, 1),
          'packages/three/lib': (0, 0),
          'packages/two/bin': (0, 1),
        },
      );
    });

    test('resolve when the root is reached through a symlink', () async {
      final project = TestProject({
        'real/pubspec.yaml': 'name: app\n',
        'real/bin/main.dart': "import 'package:app/a.dart';\nvoid main() {}\n",
        'real/lib/a.dart': 'void a() {}\n',
      });
      Link(p.join(project.root.path, 'link')).createSync('real');
      final result = await project.run(['modules', '--root=link']);
      expect(result.out, startsWith('1. lib: 1 user × 0 dependencies'));
    }, testOn: '!windows');
  });

  test('files directly in the root form the module "."', () async {
    expect(
      await _modules({
        'quality.yaml': "paths: ['.']\n",
        'a.dart': "import 'b/%62.dart';\nvoid a() {}\n",
        'b/b.dart': '',
      }),
      {'b': (1, 0), '.': (0, 1)},
    );
  });

  test('ignores suppression comments and disabled metrics', () async {
    expect(
      await _modules({
        'lib/a.dart': '// quality:ignore malformed\nvoid a() {}\n',
      }),
      {'lib': (0, 0)},
    );
  });

  test('shows 10 by default, and --output writes to a file', () async {
    final project = TestProject({
      for (var i = 0; i < 11; i++) 'lib/m$i/a.dart': '',
    });
    final json = await _json(project);
    expect(json['modules'], hasLength(10));
    expect(json['moduleCount'], 11);
    final result = await project.run(['modules', '-o', 'out.txt']);
    expect(result.out, isEmpty);
    expect(project.read('out.txt'), contains('lib/m0'));
  });

  group('gives 2', () {
    for (final argument in ['--top=0', '--top=x', 'lib']) {
      test(argument, () async {
        final project = TestProject({'lib/a.dart': ''});
        expect((await project.run(['modules', argument])).code, 2);
      });
    }

    test('for mistakes in the config or the syntax, or no files', () async {
      for (final files in [
        {'lib/a.dart': 'void f( {}\n'},
        {'lib/a.dart': '', 'quality.yaml': 'unknown: 1'},
        <String, String>{},
      ]) {
        final result = await TestProject(files).run(['modules']);
        expect(result.code, 2);
        expect(result.out, isEmpty);
      }
    });
  });
}
