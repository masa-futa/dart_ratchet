import 'package:dart_ratchet/src/analysis/metrics/cyclomatic_complexity.dart';
import 'package:dart_ratchet/src/analysis/metrics/max_nesting.dart';
import 'package:test/test.dart';

import '../support.dart';

/// Complexity and nesting depth.
(int, int) _measure(String body) {
  final source = 'void f() { $body }';
  return (
    measure(const CyclomaticComplexity(), source)['f']!,
    measure(const MaxNesting(), source)['f']!,
  );
}

void main() {
  // Complexity is 1 + the number of branches. The comments list the branches.
  for (final (name, body, complexity, nesting) in [
    ('no branches', 'print(1);', 1, 0),
    ('if / else', 'if (a) {} else {}', 2, 1),
    // if + if
    ('else if does not nest', 'if (a) {} else if (b) {} else {}', 3, 1),
    ('else if with a label', 'if (a) {} else l: if (b) {}', 3, 1),
    ('nested if', 'if (a) { if (b) {} }', 3, 2),
    ('if inside else nests', 'if (a) {} else { if (b) {} }', 3, 2),
    (
      'loops',
      'for (;;) {} for (final x in y) {} while (a) {} do {} while (b);',
      5,
      1,
    ),
    // on clause + catch clause
    ('try', 'try {} on A {} catch (e) {} finally {}', 3, 1),
    ('?:, &&, ||, ??, ??=', 'x = a && b || c ? d ?? e : g; x ??= 1;', 6, 0),
    ('?. and ! do not count', 'a?.b(); a!.b();', 1, 0),
    // 1, 2 and 3. default does not count.
    (
      'cases that share a body',
      'switch (a) { case 1: case 2: b(); case 3: c(); default: }',
      4,
      1,
    ),
    // 1, int _ and the _ with when. The last _ does not count.
    (
      'switch expression',
      'x = switch (a) { 1 => 0, int _ => 1, _ when b => 2, _ => 3 };',
      4,
      1,
    ),
    // One case + the && in when. The || in the pattern does not count.
    ('when and patterns', 'switch (a) { case 1 || 2 when b && c: }', 3, 1),
    // if + for + else if
    (
      'collection if / for',
      'x = [if (a) 1 else if (b) 2, for (final y in z) if (c) y];',
      5,
      2,
    ),
    // if + the if in the closure
    (
      'a closure keeps the outer depth and does not nest by itself',
      'if (a) { g(() { if (b) {} }); }',
      3,
      2,
    ),
    ('includes local functions', 'void g() { if (a) {} } if (b) {}', 3, 1),
  ]) {
    test(name, () => expect(_measure(body), (complexity, nesting)));
  }

  test('switch in the Dart 2 grammar, and extension types', () {
    // 1 + two cases
    expect(
      measure(const CyclomaticComplexity(), '''
// @dart=2.19
void f(int a) {
  switch (a) {
    case 1:
    case 2:
      break;
    default:
  }
}
'''),
      {'f': 3},
    );
    expect(
      measure(const CyclomaticComplexity(), '''
extension type Id(int value) {
  Id.of(int? x) : this(x ?? 0);
  bool get ok => value > 0 && value < 9;
}
'''),
      {'Id.new': 1, 'Id.of': 2, 'Id.ok': 2},
    );
  });

  test('does not count inside annotations', () {
    expect(
      measure(
        const CyclomaticComplexity(),
        '@A(true && false) void f(@B(true || false) int x) {}',
      ),
      {'f': 1},
    );
  });

  test(
    'skips abstract methods, measures initializers and the body of a primary '
    'constructor',
    () {
      const source = '''
abstract class C(int x) {
  final f = () => a ? 1 : 2;
  void m();
  this : assert(x > 0 || x < 0) {
    if (x > 1) {}
  }
}
''';
      // C.new: 1 + || + if
      expect(measure(const CyclomaticComplexity(), source), {
        'C.new': 3,
        'C.f': 2,
      });
      expect(measure(const MaxNesting(), source), {'C.new': 1, 'C.f': 0});
    },
  );
}
