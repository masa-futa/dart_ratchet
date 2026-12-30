import 'package:test/test.dart';

import '../support.dart';

const _bad = 'void f(int a, int b, int c, int d, int e, int g) {}\n';

void main() {
  test('設定の error と threshold で合否が変わる', () async {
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

  test('--disable と --only、無効な指標の表示', () async {
    final project = TestProject({
      'lib/a.dart': _bad,
      'quality.yaml': 'metrics: {parameter-count: false}',
    });
    final off = await project.run(['check']);
    expect(off.out, contains('無効な指標: parameter-count'));
    expect(off.out, contains('警告 0件'));
    final only = await project.run(['check', '--only', 'parameter-count']);
    expect(only.out, contains('警告 1件'));
    project.write('quality.yaml', '');
    final disabled = await project.run(['check', '--disable=parameter-count']);
    expect(disabled.out, contains('警告 0件'));
  });

  test('除外コメントで外し、件数を表示する', () async {
    final project = TestProject({
      'lib/a.dart': '// quality:ignore parameter-count -- 外部の形に合わせる\n$_bad',
    });
    final result = await project.run(['check']);
    expect(result.out, contains('警告 0件'));
    expect(result.out, contains('除外コメント: 1件(外した計測 1件)'));
  });

  test('paths を測り、渡したパスを優先する', () async {
    final project = TestProject({
      'lib/a.dart': '',
      'tool/b.dart': _bad,
      'quality.yaml': 'paths: [tool]',
    });
    expect((await project.run(['check'])).out, contains('警告 1件'));
    expect((await project.run(['check', 'lib'])).out, contains('警告 0件'));
  });

  test('設定と除外コメントの誤りは 2', () async {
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
  });
}
