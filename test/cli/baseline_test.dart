import 'dart:convert';

import 'package:test/test.dart';

import '../support.dart';

const _config = 'metrics: {parameter-count: {threshold: 1, severity: error}}';

void main() {
  TestProject project({String source = 'void f(int a, int b) {}\n'}) =>
      TestProject({'quality.yaml': _config, 'lib/a.dart': source});

  test(
    'recorded violations pass, regressions and new violations give 1',
    () async {
      final p = project();
      expect((await p.run(['check'])).code, 1);
      final recorded = await p.run(['baseline']);
      expect(recorded.code, 0);
      expect(
        recorded.out,
        'Recorded 1 entry in quality_baseline.json '
        '(1 added or loosened, 0 improved or resolved, 0 now excluded)\n',
      );

      final same = await p.run(['check']);
      expect(same.code, 0);
      expect(same.out, contains('1 existing violation\n'));

      p.write('lib/a.dart', 'void f(int a, int b, int c) {}\n');
      final worse = await p.run(['check']);
      expect(worse.code, 1);
      expect(worse.out, contains('Parameter count 3, limit 1, reference 2'));

      p.write(
        'lib/a.dart',
        'void f(int a, int b) {}\nvoid g(int a, int b) {}\n',
      );
      expect((await p.run(['check'])).code, 1);
    },
  );

  test('gives 0 when lines shift or unrelated code changes', () async {
    final p = project();
    await p.run(['baseline']);
    final before = p.read('quality_baseline.json');
    p.write(
      'lib/a.dart',
      '// Added.\n\nvoid g() {}\nvoid f(int a, int b) {}\n',
    );
    expect((await p.run(['check'])).code, 0);
    await p.run(['baseline']);
    expect(p.read('quality_baseline.json'), before);
  });

  test('records one entry per line, without line numbers', () async {
    final p = project();
    await p.run(['baseline']);
    final text = p.read('quality_baseline.json');
    expect(
      text,
      contains(
        '\n    {"file":"lib/a.dart","symbol":"f",'
        '"metric":"parameter-count","value":2}\n',
      ),
    );
    expect(jsonDecode(text), containsPair('schemaVersion', 1));
  });

  test(
    'points out improvements, including deleted files but not files that were '
    'not measured',
    () async {
      final p = project();
      p.write('lib/b.dart', 'void h(int a, int b) {}\n');
      p.write('lib/c.dart', '');
      await p.run(['baseline']);
      expect(
        (await p.run(['check', 'lib/c.dart'])).out,
        isNot(contains('Improved since the baseline')),
      );
      p.write('lib/a.dart', 'void f() {}\n');
      p.delete('lib/b.dart');
      expect(
        (await p.run(['check'])).out,
        contains('Improved since the baseline: 2 entries.'),
      );
      expect(
        (await p.run(['baseline'])).out,
        contains(
          'Recorded 0 entries in quality_baseline.json '
          '(0 added or loosened, 2 improved or resolved, 0 now excluded)',
        ),
      );
    },
  );

  group('an entry that disappears without its value going down is not an '
      'improvement', () {
    for (final (name, path, content) in [
      (
        'threshold',
        'quality.yaml',
        'metrics: {parameter-count: {threshold: 9}}',
      ),
      ('disabled', 'quality.yaml', 'metrics: {parameter-count: false}'),
      ('exclude', 'quality.yaml', 'exclude: [lib/a.dart]'),
      (
        'suppression comment',
        'lib/a.dart',
        '// quality:ignore parameter-count -- x\nvoid f(int a, int b, int c) {}',
      ),
    ]) {
      test(name, () async {
        final p = project();
        p.write('lib/b.dart', '');
        await p.run(['baseline']);
        p.write(path, content);
        expect(
          (await p.run(['check'])).out,
          isNot(contains('Improved since the baseline')),
        );
        expect(
          (await p.run(['baseline'])).out,
          contains(
            '0 added or loosened, 0 improved or resolved, 1 now excluded',
          ),
        );
      });
    }
  });

  test('--no-baseline, missing file, broken file, path argument', () async {
    final p = project();
    await p.run(['baseline']);
    expect((await p.run(['check', '--no-baseline'])).code, 1);
    expect((await p.run(['check', '--baseline', 'x.json'])).code, 2);
    expect((await p.run(['baseline', 'lib/a.dart'])).code, 2);
    p.write('quality_baseline.json', '{"schemaVersion": 1}');
    expect((await p.run(['check'])).code, 2);
    expect((await p.run(['baseline'])).code, 2);
  });

  group('--base-report', () {
    Future<void> saveBase(TestProject p) =>
        p.run(['check', '--no-baseline', '--format=json', '-o', 'base.json']);

    test('is the reference if there is no baseline file', () async {
      final p = project();
      await saveBase(p);
      const check = ['check', '--base-report', 'base.json'];
      expect((await p.run(check)).code, 0);
      p.write('lib/a.dart', 'void f(int a, int b, int c) {}\n');
      expect((await p.run(check)).code, 1);
    });

    test(
      'only sets "before" if there is a baseline file, and does not change the '
      'verdict',
      () async {
        final p = project(source: 'void f(int a, int b, int c) {}\n');
        await p.run(['baseline']);
        p.write('lib/a.dart', 'void f(int a) {}\n');
        await saveBase(p);
        p.write('lib/a.dart', 'void f(int a, int b) {}\n');
        final result = await p.run([
          'check',
          '--base-report=base.json',
          '--format=json',
        ]);
        expect(result.code, 0);
        final json = jsonDecode(result.out) as Map<String, Object?>;
        final finding = (json['findings']! as List<Object?>).single;
        expect(finding, containsPair('status', 'existing'));
        expect(finding, containsPair('baseline', 3));
        expect(finding, containsPair('before', 1));
      },
    );
  });
}
