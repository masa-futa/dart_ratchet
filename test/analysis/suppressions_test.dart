import 'package:dart_ratchet/src/analysis/suppressions.dart';
import 'package:dart_ratchet/src/model/failure.dart';
import 'package:dart_ratchet/src/model/measurement.dart';
import 'package:test/test.dart';

import '../support.dart';

void main() {
  List<SuppressionComment> comments(String source) =>
      parseSuppressions(parse(source), {'lcom4', 'type-cast'});

  test('行の後ろならその行、単独なら次のコードの行に効く', () {
    final found = comments('''
// quality:ignore lcom4 -- 先頭
@A()
class C {
  int a = 1; // quality:ignore type-cast, lcom4 -- 後ろ
  // quality:ignore type-cast -- 次

  /// 説明。
  int b = 2;
}
// quality:ignore lcom4 -- 後ろに何もない
''');
    expect(found.map((c) => c.suppression.line), [1, 4, 5, 10]);
    expect(found.map((c) => c.targetLine), [2, 4, 8, null]);
    expect(found[1].suppression.metrics, ['type-cast', 'lcom4']);
    expect(found[1].suppression.reason, '後ろ');
  });

  test('文字列とドキュメントコメントの中には反応しない', () {
    expect(
      comments("/// quality:ignore\nvar a = '// quality:ignore';"),
      isEmpty,
    );
  });

  test('文章の中で触れただけなら反応しない', () {
    expect(comments('// 詳しくは quality:ignore の説明を見る\nvar a;'), isEmpty);
  });

  test('CRLF でも理由に改行を含めない', () {
    final found = comments('// quality:ignore lcom4 -- 理由\r\nvar a;\r\n');
    expect(found.single.suppression.reason, '理由');
    expect(found.single.targetLine, 2);
  });

  for (final comment in [
    '// quality:ignore',
    '// quality:ignore lcom4',
    '// quality:ignore lcom4 --',
    '// quality:ignore lcom4 -- ',
    '// quality:ignore -- 理由',
    '// quality:ignore_for_file lcom4 -- 理由',
    '// quality:ignore lcom5 -- 理由',
    '// quality: ignore lcom4 -- 理由',
    '/* quality:ignore lcom4 -- 理由 */',
    '// メモ // quality:ignore lcom4 -- 理由',
  ]) {
    test('断る: $comment', () {
      expect(
        () => comments('\n$comment\nvar a;'),
        throwsA(
          isA<RatchetException>().having(
            (e) => e.message,
            'message',
            startsWith('lib/a.dart:2: '),
          ),
        ),
      );
    });
  }

  test('宣言はアノテーションから名前までの行で外す', () {
    const m = Measurement(
      metric: 'm',
      file: 'a',
      symbol: 'f',
      startLine: 2,
      line: 4,
      value: 9,
    );
    expect(applySuppressions(m, {1, 5}), (m, 0));
    expect(applySuppressions(m, {2}), (null, 1));
    expect(applySuppressions(m, {4}), (null, 1));
  });

  test('出現は行ごとに外し、残らなければ計測値も外す', () {
    const m = Measurement(
      metric: 'm',
      file: 'a',
      line: 2,
      value: 3,
      occurrences: [2, 2, 7],
    );
    final (rest, count) = applySuppressions(m, {2});
    expect((rest!.value, rest.line, count), (1, 7, 2));
    expect(applySuppressions(m, {2, 7}), (null, 3));
  });
}
