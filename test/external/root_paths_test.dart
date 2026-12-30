import 'dart:io';

import 'package:dart_ratchet/src/external/root_paths.dart';
import 'package:test/test.dart';

import '../support.dart';

void main() {
  test('ルートの外はファイル名だけ。前方一致では内側としない', () {
    final paths = RootPaths('/work/app');
    expect(paths.relative('/work/app/lib/a.dart'), 'lib/a.dart');
    expect(paths.relative('/work/app2/lib/a.dart'), 'a.dart');
    expect(paths.relative('test/a_test.dart'), 'test/a_test.dart');
  }, testOn: '!windows');

  test('リンクを解決したパスも、しないパスも相対パスになる', () {
    final project = TestProject({'real/lib/a.dart': ''});
    final link = '${project.root.path}/link';
    Link(link).createSync('real');
    final resolved = File('$link/lib/a.dart').resolveSymbolicLinksSync();
    expect(RootPaths(link).relative(resolved), 'lib/a.dart');
    expect(RootPaths(link).relative('$link/lib/a.dart'), 'lib/a.dart');
    expect(
      RootPaths('${project.root.path}/real').relative('$link/lib/a.dart'),
      'lib/a.dart',
    );
  }, testOn: '!windows');

  test('文の中のルートを取り除く', () {
    final paths = RootPaths('/work/my app');
    expect(
      paths.scrub(
        "'/work/my app/a.txt' file:///work/my%20app/b.dart "
        'in /work/my app. (/work/my app/) -I/work/my app/inc',
      ),
      "'a.txt' b.dart in .. (.) -Iinc",
    );
    // ルートと名前が似た、外のパス。
    final app = RootPaths('/work/app');
    expect(app.scrub('/work/app2/c /work/app.bak/d /x/work/app/e'), 'c d e');
    expect(RootPaths('/').scrub('a / b'), 'a / b');
  }, testOn: '!windows');
}
