import 'package:test/test.dart';

import '../support.dart';

const _bad = 'void f(int a, int b, int c, int d, int e, int g) {}\n';

void main() {
  test('severity and threshold in the config change the verdict', () async {
    final project = TestProject({
      'lib/a.dart': _bad,
      'quality.yaml': 'metrics: {parameter-count: {severity: error}}',
    });
    expect((await project.run(['check'])).code, 1);
    project.write(
      'other.yaml',
      'metrics: {parameter-count: {severity: error, threshold: 6}}',
    );
    expect((await project.run(['check', '--config', 'other.yaml'])).code, 0);
  });

  test('--disable, --only, and the list of disabled metrics', () async {
    final project = TestProject({
      'lib/a.dart': _bad,
      'quality.yaml': 'metrics: {parameter-count: false}',
    });
    final off = await project.run(['check']);
    expect(off.out, contains('Disabled metrics: parameter-count'));
    expect(off.out, contains('0 warnings'));
    final only = await project.run(['check', '--only', 'parameter-count']);
    expect(only.out, contains('1 warning,'));
    project.write('quality.yaml', '');
    final disabled = await project.run(['check', '--disable=parameter-count']);
    expect(disabled.out, contains('0 warnings'));
  });

  test('a suppression comment suppresses, and is counted in the output', () async {
    final project = TestProject({
      'lib/a.dart':
          '// quality:ignore parameter-count -- matches an external API\n$_bad',
    });
    final result = await project.run(['check']);
    expect(result.out, contains('0 warnings'));
    expect(
      result.out,
      contains('Suppression comments: 1 (1 measurement suppressed)'),
    );
  });

  test(
    'measures paths from the config, but prefers paths given as arguments',
    () async {
      final project = TestProject({
        'lib/a.dart': '',
        'tool/b.dart': _bad,
        'quality.yaml': 'paths: [tool]',
      });
      expect((await project.run(['check'])).out, contains('1 warning,'));
      expect((await project.run(['check', 'lib'])).out, contains('0 warnings'));
    },
  );

  test(
    'gives 2 for mistakes in the config or in suppression comments',
    () async {
      final project = TestProject({
        'lib/a.dart': '',
        'lib/b.dart': '// quality:ignore parameter-count\nvar a;',
        'bad.yaml': 'metrics: 1',
      });
      for (final arguments in [
        ['check'],
        ['check', 'lib/a.dart', '--config', 'bad.yaml'],
        ['check', 'lib/a.dart', '--config', 'none.yaml'],
        ['check', 'lib/a.dart', '--only', 'foo'],
        [
          'check',
          'lib/a.dart',
          '--only=parameter-count',
          '--disable=parameter-count',
        ],
      ]) {
        expect((await project.run(arguments)).code, 2, reason: '$arguments');
      }
    },
  );
}
