import 'dart:convert';

import 'package:test/test.dart';

import '../support.dart';

const _config = 'metrics: {parameter-count: {threshold: 1, severity: error}}';

void main() {
  TestProject project({String source = 'void f(int a, int b) {}\n'}) =>
      TestProject({'quality.yaml': _config, 'lib/a.dart': source});

  test('記録した違反は許容し、悪化と新しい違反は 1 にする', () async {
    final p = project();
    expect((await p.run(['check'])).code, 1);
    final recorded = await p.run(['baseline']);
    expect(recorded.code, 0);
    expect(recorded.out, contains('1件を記録しました(追加・緩和 1件、改善・解消 0件、対象外になったもの 0件)'));

    final same = await p.run(['check']);
    expect(same.code, 0);
    expect(same.out, contains('既存の違反 1件'));

    p.write('lib/a.dart', 'void f(int a, int b, int c) {}\n');
    final worse = await p.run(['check']);
    expect(worse.code, 1);
    expect(worse.out, contains('引数の数 3、上限 1、基準 2'));

    p.write('lib/a.dart', 'void f(int a, int b) {}\nvoid g(int a, int b) {}\n');
    expect((await p.run(['check'])).code, 1);
  });

  test('行がずれても、無関係な変更があっても 0', () async {
    final p = project();
    await p.run(['baseline']);
    final before = p.read('quality_baseline.json');
    p.write('lib/a.dart', '// 足した行\n\nvoid g() {}\nvoid f(int a, int b) {}\n');
    expect((await p.run(['check'])).code, 0);
    await p.run(['baseline']);
    expect(p.read('quality_baseline.json'), before);
  });

  test('記録の形。1項目1行で、行番号を含まない', () async {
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

  test('良くなったら案内し、消えたファイルも数える。測らないファイルは数えない', () async {
    final p = project();
    p.write('lib/b.dart', 'void h(int a, int b) {}\n');
    p.write('lib/c.dart', '');
    await p.run(['baseline']);
    expect(
      (await p.run(['check', 'lib/c.dart'])).out,
      isNot(contains('良くなった')),
    );
    p.write('lib/a.dart', 'void f() {}\n');
    p.delete('lib/b.dart');
    expect((await p.run(['check'])).out, contains('良くなった項目が 2件'));
    expect(
      (await p.run(['baseline'])).out,
      contains('0件を記録しました(追加・緩和 0件、改善・解消 2件、対象外になったもの 0件)'),
    );
  });

  group('値が下がらずに消えた項目は、改善と数えない', () {
    for (final (name, path, content) in [
      ('しきい値', 'quality.yaml', 'metrics: {parameter-count: {threshold: 9}}'),
      ('無効化', 'quality.yaml', 'metrics: {parameter-count: false}'),
      ('exclude', 'quality.yaml', 'exclude: [lib/a.dart]'),
      (
        '除外コメント',
        'lib/a.dart',
        '// quality:ignore parameter-count -- x\nvoid f(int a, int b, int c) {}',
      ),
    ]) {
      test(name, () async {
        final p = project();
        p.write('lib/b.dart', '');
        await p.run(['baseline']);
        p.write(path, content);
        expect((await p.run(['check'])).out, isNot(contains('良くなった')));
        expect(
          (await p.run(['baseline'])).out,
          contains('追加・緩和 0件、改善・解消 0件、対象外になったもの 1件'),
        );
      });
    }
  });

  test('--no-baseline、無いファイル、壊れたファイル、パス指定', () async {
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

    test('基準のファイルがなければ判定に使う', () async {
      final p = project();
      await saveBase(p);
      const check = ['check', '--base-report', 'base.json'];
      expect((await p.run(check)).code, 0);
      p.write('lib/a.dart', 'void f(int a, int b, int c) {}\n');
      expect((await p.run(check)).code, 1);
    });

    test('基準のファイルがあれば「変更前」だけに使い、合否を変えない', () async {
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
    });
  });
}
