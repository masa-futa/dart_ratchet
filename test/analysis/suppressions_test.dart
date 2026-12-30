import 'package:dart_ratchet/src/analysis/suppressions.dart';
import 'package:dart_ratchet/src/model/failure.dart';
import 'package:dart_ratchet/src/model/measurement.dart';
import 'package:test/test.dart';

import '../support.dart';

void main() {
  List<SuppressionComment> comments(String source) =>
      parseSuppressions(parse(source), {'lcom4', 'type-cast'});

  test(
    'applies to its own line after code, or else to the next line of code',
    () {
      final found = comments('''
// quality:ignore lcom4 -- first
@A()
class C {
  int a = 1; // quality:ignore type-cast, lcom4 -- trailing
  // quality:ignore type-cast -- next

  /// Description.
  int b = 2;
}
// quality:ignore lcom4 -- nothing follows
''');
      expect(found.map((c) => c.suppression.line), [1, 4, 5, 10]);
      expect(found.map((c) => c.targetLine), [2, 4, 8, null]);
      expect(found[1].suppression.metrics, ['type-cast', 'lcom4']);
      expect(found[1].suppression.reason, 'trailing');
    },
  );

  test('ignores strings and doc comments', () {
    expect(
      comments("/// quality:ignore\nvar a = '// quality:ignore';"),
      isEmpty,
    );
  });

  test('ignores a mention in the middle of a sentence', () {
    expect(comments('// See quality:ignore for details.\nvar a;'), isEmpty);
  });

  test('keeps line breaks out of the reason with CRLF too', () {
    final found = comments('// quality:ignore lcom4 -- reason\r\nvar a;\r\n');
    expect(found.single.suppression.reason, 'reason');
    expect(found.single.targetLine, 2);
  });

  for (final comment in [
    '// quality:ignore',
    '// quality:ignore lcom4',
    '// quality:ignore lcom4 --',
    '// quality:ignore lcom4 -- ',
    '// quality:ignore -- reason',
    '// quality:ignore_for_file lcom4 -- reason',
    '// quality:ignore lcom5 -- reason',
    '// quality: ignore lcom4 -- reason',
    '/* quality:ignore lcom4 -- reason */',
    '// Note // quality:ignore lcom4 -- reason',
  ]) {
    test('rejects $comment', () {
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

  test(
    'suppresses a declaration on any line from its annotations to its name',
    () {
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
    },
  );

  test('suppresses occurrences line by line, and the measurement if none are '
      'left', () {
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
