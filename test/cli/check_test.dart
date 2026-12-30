import 'dart:convert';

import 'package:test/test.dart';

import '../support.dart';

const _bad = 'void f(int a, int b, int c, int d, int e, int g) {}\n';

void main() {
  test('違反がなければ 0、警告だけでも 0', () async {
    final project = TestProject({'lib/a.dart': _bad});
    final result = await project.run(['check']);
    expect(result.code, 0);
    expect(result.out, contains('警告 lib/a.dart:1 f: 引数の数 6、上限 5'));
    expect(result.out, contains('無効な指標: なし / 除外コメント: 0件'));
  });

  test('構文エラー、使い方の誤り、無いパス、ルートの外は 2', () async {
    final project = TestProject({'lib/a.dart': 'void f( {'});
    for (final (arguments, message) in [
      (['check'], 'lib/a.dart:1: 構文エラー'),
      (['check', '--format', 'xml'], 'xml'),
      (['chek'], 'chek'),
      (['check', 'nothing'], 'nothing がありません'),
      (['check', '..'], 'の外にあります'),
      (['check', '--root', 'nothing'], 'がありません'),
    ]) {
      final result = await project.run(arguments);
      expect(result.code, 2, reason: '$arguments');
      expect(result.err, contains(message));
      expect(result.out, isEmpty);
    }
  });

  test('lib も bin もなければ 2', () async {
    final result = await TestProject({'a.txt': ''}).run(['check']);
    expect(result.code, 2);
  });

  test('重なる paths は1回だけ測る', () async {
    final project = TestProject({'lib/src/a.dart': _bad});
    expect(
      (await project.run(['check', 'lib', 'lib/src', 'lib/src/a.dart'])).out,
      (await project.run(['check'])).out,
    );
  });

  test('生成コード、build、隠しディレクトリを読まない', () async {
    final project = TestProject({
      'lib/a.dart': '',
      'lib/a.g.dart': _bad,
      'lib/build/b.dart': _bad,
      'lib/.x/c.dart': _bad,
    });
    final result = await project.run(['check']);
    expect(result.out, contains('計測 1ファイル(対象外 1ファイル)'));
    expect(result.out, contains('警告 0件'));
  });

  test('設定のある祖先をルートにし、どこから実行しても同じ JSON になる', () async {
    final project = TestProject({'quality.yaml': '', 'lib/src/a.dart': _bad});
    final top = await project.run(['check', '--format', 'json']);
    final nested = await project.run([
      'check',
      '--format',
      'json',
    ], from: 'lib/src');
    expect(nested.out, top.out);
    final json = jsonDecode(top.out) as Map<String, Object?>;
    expect(json['schemaVersion'], 1);
    expect(top.out, isNot(contains(project.root.path)));
  });

  test('--output はファイルに書く', () async {
    final project = TestProject({'lib/a.dart': ''});
    final result = await project.run([
      'check',
      '--format=json',
      '--output=r.json',
    ]);
    expect(result.out, isEmpty);
    expect(project.read('r.json'), contains('"schemaVersion": 1'));
  });

  test('--help と --version は 0', () async {
    final project = TestProject({});
    expect((await project.run(['--help'])).code, 0);
    expect((await project.run(['--version'])).out, startsWith('dart_ratchet '));
  });
}
