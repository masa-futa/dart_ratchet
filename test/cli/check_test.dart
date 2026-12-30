import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import '../support.dart';

const _bad = 'void f(int a, int b, int c, int d, int e, int g) {}\n';

void main() {
  test('違反がなければ 0、警告だけでも 0', () async {
    final project = TestProject({'lib/a.dart': _bad});
    final result = await project.run(['check']);
    expect(result.code, 0);
    expect(result.out, contains('警告 lib/a.dart:1 f: 引数の数 6、上限 5'));
    expect(result.out, contains('無効な指標: なし / 除外コメント: 0件(外した計測 0件)'));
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

  test('生成コード、直下の build、隠しディレクトリを読まない', () async {
    final project = TestProject({
      'lib/a.dart': '',
      'lib/a.g.dart': _bad,
      'lib/src/build/b.dart': _bad,
      'lib/.x/c.dart': _bad,
      'pubspec.yaml': '',
      'build/d.dart': _bad,
    });
    final result = await project.run(['check', '.']);
    expect(result.out, contains('計測 2ファイル(対象外 1ファイル)'));
    expect(result.out, contains('警告 lib/src/build/b.dart:1'));
    expect(result.out, contains('警告 1件'));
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

  test('--allow-empty は、ないパスと0件を空の結果にする', () async {
    final project = TestProject({'quality.yaml': 'paths: [lib, tool]'});
    for (final arguments in [
      ['check', '--allow-empty'],
      ['check', '--allow-empty', 'nothing'],
    ]) {
      final result = await project.run(arguments);
      expect(result.code, 0);
      expect(result.out, contains('計測 0ファイル'));
    }
    expect((await project.run(['check'])).code, 2);
  });

  test('ファイル名の改行から、ログのコマンドを作らせない', () async {
    const name = 'lib/a\n::error::x.dart';
    final ok = await TestProject({name: _bad}).run(['check']);
    expect(ok.out, contains(r'警告 lib/a\u000a::error::x.dart:1'));
    final broken = await TestProject({name: 'void f( {'}).run(['check']);
    expect(broken.err, isNot(contains('\n::error')));
  }, testOn: '!windows');

  test('計測するファイルがなければ合格にしない', () async {
    final result = await TestProject({'lib/a.txt': ''}).run(['check']);
    expect(result.code, 2);
    expect(result.err, contains('計測する Dart ファイルがありません'));
  });

  test('想定外の落ち方も 2', () async {
    final deep = 'final x = ${'1+' * 60000}1;';
    final result = await TestProject({'lib/a.dart': deep}).run(['check']);
    expect(result.code, 2);
    expect(result.err, contains('内部エラー'));
  });

  test('ルートとパスの片方だけがリンクを通っても測れる', () async {
    final project = TestProject({'real/lib/a.dart': _bad});
    Link('${project.root.path}/link').createSync('real');
    final result = await project.run(['check', '--root', 'link', 'real/lib']);
    expect(result.code, 0);
    expect(result.out, contains('警告 lib/a.dart:1'));
  }, testOn: '!windows');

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
