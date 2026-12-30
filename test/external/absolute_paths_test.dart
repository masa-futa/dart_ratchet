import 'package:dart_ratchet/src/external/absolute_paths.dart';
import 'package:test/test.dart';

void main() {
  test('絶対パスと file URI はファイル名だけにする', () {
    for (final (text, expected) in [
      (
        '/Users/me/.pub-cache/hosted/x/lib/a.dart:3:4: Error',
        'a.dart:3:4: Error',
      ),
      ('at /home/runner/work/a.dart.', 'at a.dart.'),
      ('file:///opt/sdk/b.dart 3:4', 'b.dart 3:4'),
      ('file:///C:/Users/me/b.dart', 'b.dart'),
      (r'C:\Users\me\a.dart:3 D:/x/b.dart', 'a.dart:3 b.dart'),
      (r'(C:\Users\me)', '(me)'),
      ('-I/opt/x/inc --packages=/a/b.json', '-Iinc --packages=b.json'),
      ("Directory: '/tmp/abc/My App/x'", "Directory: 'x'"),
      ("'/a/b.dart' and '/c/d.dart'", "'b.dart' and 'd.dart'"),
      ('"/a/b /c/d"', '"b d"'),
      ('</a/b> [/a/b] /a/b/', '<b> [b] b'),
      ('/a/x,/b/y:/c/z', 'x,y:z'),
      ('ファイル/Users/me/a.dart、「/a/b」', 'ファイルa.dart、「b」'),
    ]) {
      expect(hideAbsolutePaths(text), expected, reason: text);
    }
  });

  test('ふつうの文章は変えない', () {
    for (final text in [
      'a/b and/or c/d/e',
      'https://dart.dev/x/y http://localhost:8080/a/b?p=/c/d',
      "'https://dart.dev/x/y'",
      'package:foo/bar.dart dart:io',
      '// comment //a/b /* x */ /// doc',
      '1 / 2 / 3 と 10/12/31',
      '入力/出力/確認',
      r'./a/b ../a/b ~/a/b $HOME/a/b **/a/b',
      '<div></div><br/> /login',
      'test/a_test.dart:3:4: Error',
      r'\d+/\w+/x key:value',
    ]) {
      expect(hideAbsolutePaths(text), text);
    }
  });
}
