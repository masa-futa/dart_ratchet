import 'package:dart_ratchet/src/analysis/metrics/ignore_comment.dart';
import 'package:test/test.dart';

import '../support.dart';

void main() {
  List<int>? lines(String source) {
    final m = const IgnoreComment()
        .measure(parse(source), const {})
        .firstOrNull;
    if (m == null) return null;
    expect(m.value, m.occurrences.length);
    expect(m.line, m.occurrences.first);
    expect(m.symbol, isEmpty);
    return m.occurrences;
  }

  // Checked against `dart analyze` in Dart 3.14, except where noted.
  for (final (comment, count) in [
    ('// ignore: a', 1),
    ('//ignore:a', 1),
    ('//   ignore:\ta', 1),
    ('///ignore: a', 1),
    ('/// ignore: a', 1),
    ('////  ignore: a', 1),
    ('// ignore: A_B', 1),
    ('// ignore: a, b', 2),
    ('// ignore: a , b,c', 3),
    ('// ignore: a,', 1),
    ('// ignore: type=lint', 1),
    ('// ignore: type = lint, a', 2),
    ('// ignore: TYPE=LINT why', 1),
    ('// ignore: some_plugin/a, b', 2),
    ('// ignore: a because of b', 1),
    ('// ignore: a - why', 1),
    ('// ignore: a // why, really', 1),
    ('// ignore: a, b -- why', 2),
    ('// ignore: a, b // why', 2),
    ('// ignore: a, b (why)', 2),
    ('// ignore: a\twhy', 1),
    ('// ignore_for_file: a, type=lint', 2),
    ('//ignore_for_file: a', 1),
    ('//  ignore_for_file: a', 1),
    // The analyzer reads `from` and `b` as names here.
    ('// ignore: a, from riverpod', 1),
    ('// ignore: a, from riverpod, internal', 1),
    ('// ignore: a, b why', 1),
    ('// ignore: a, b 理由', 1),
    // It reads `not` as a name too, which silences nothing.
    ('// ignore: not public', 1),
    ('// ignore:', 0),
    ('// ignore: , a', 0),
    ('// ignore: a,, b', 1),
    ('// ignore: a: why', 0),
    ('// ignore: a. why', 0),
    ('// ignore: a(why)', 0),
    ('// ignore: a-b, c', 0),
    ('// ignore: 1a', 0),
    ('// ignore: p/1a', 0),
    ('// ignore: type, a', 0),
    ('// ignore: type=a/b', 0),
    ('// ignore: a\u3000why', 0),
    ('// ignore: a\u00a0why', 0),
    ('//\tignore: a', 0),
    ('// ignore : a', 0),
    ('// Ignore: a', 0),
    ('// Note: ignore: a', 0),
    ('// // ignore: a', 0),
    ('/// ignore_for_file: a', 0),
    ('/* ignore: a */', 0),
    ('// quality:ignore a -- why', 0),
  ]) {
    test('$comment counts $count', () {
      expect(countIgnored(comment), count);
    });
  }

  test('does not count text in strings', () {
    expect(
      lines('''
var a = '// ignore: a';
var b = """
// ignore_for_file: a
""";
'''),
      isNull,
    );
  });

  test('is on the line of code the comment belongs to', () {
    expect(
      lines('''
// ignore_for_file: a, b
// Copyright.

import 'a.dart';

var a = 1; // ignore: a
// ignore: a

/// Description.
var b = f(
  1,
  // ignore: a
  2,
);
void c() {
  try {
    // ignore: a
  } catch (_) {}
}
// ignore_for_file: c
'''),
      [4, 4, 6, 10, 13, 18, 20],
    );
  });

  test('is on the last line of a multi-line string before it', () {
    expect(lines('var a = [\n  \'\'\'\nx\n\'\'\' // ignore: a\n  ,\n];\n'), [
      4,
    ]);
  });

  test('reads CRLF', () {
    expect(lines('// ignore: a, b\r\nvar a;\r\n'), [2, 2]);
  });
}
