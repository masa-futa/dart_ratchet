import 'package:dart_ratchet/src/analysis/metrics/cyclomatic_complexity.dart';
import 'package:dart_ratchet/src/analysis/metrics/max_nesting.dart';
import 'package:test/test.dart';

import '../support.dart';

/// 複雑度とネストの深さ。
(int, int) _measure(String body) {
  final source = 'void f() { $body }';
  return (
    measure(const CyclomaticComplexity(), source)['f']!,
    measure(const MaxNesting(), source)['f']!,
  );
}

void main() {
  // 複雑度は 1 + 分岐の数。コメントは内訳。
  for (final (name, body, complexity, nesting) in [
    ('分岐なし', 'print(1);', 1, 0),
    ('if / else', 'if (a) {} else {}', 2, 1),
    // if + if
    ('else if は深くしない', 'if (a) {} else if (b) {} else {}', 3, 1),
    ('ラベル付きの else if', 'if (a) {} else l: if (b) {}', 3, 1),
    ('入れ子の if', 'if (a) { if (b) {} }', 3, 2),
    ('else の中の if は深くする', 'if (a) {} else { if (b) {} }', 3, 2),
    (
      '繰り返し',
      'for (;;) {} for (final x in y) {} while (a) {} do {} while (b);',
      5,
      1,
    ),
    // on 節 + catch 節
    ('try', 'try {} on A {} catch (e) {} finally {}', 3, 1),
    ('三項、&&、||、??、??=', 'x = a && b || c ? d ?? e : g; x ??= 1;', 6, 0),
    ('?. と ! は数えない', 'a?.b(); a!.b();', 1, 0),
    // 1 と 2 と 3。default は数えない
    (
      '本体を共有する case',
      'switch (a) { case 1: case 2: b(); case 3: c(); default: }',
      4,
      1,
    ),
    // 1 と int _ と when 付きの _。最後の _ は数えない
    (
      'switch 式',
      'x = switch (a) { 1 => 0, int _ => 1, _ when b => 2, _ => 3 };',
      4,
      1,
    ),
    // case 1 つ + when の中の &&。パターンの || は数えない
    ('when とパターン', 'switch (a) { case 1 || 2 when b && c: }', 3, 1),
    // if + for + else if
    (
      'collection if / for',
      'x = [if (a) 1 else if (b) 2, for (final y in z) if (c) y];',
      5,
      2,
    ),
    // if + クロージャの中の if
    ('クロージャは深さを引き継ぎ、自分では深くしない', 'if (a) { g(() { if (b) {} }); }', 3, 2),
    ('ローカル関数も合算する', 'void g() { if (a) {} } if (b) {}', 3, 1),
  ]) {
    test(name, () => expect(_measure(body), (complexity, nesting)));
  }

  test('Dart 2 の文法の switch と extension type', () {
    // 1 + case 2つ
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

  test('アノテーションの中は数えない', () {
    expect(
      measure(
        const CyclomaticComplexity(),
        '@A(true && false) void f(@B(true || false) int x) {}',
      ),
      {'f': 1},
    );
  });

  test('抽象は測らず、初期化子と primary constructor の本体を測る', () {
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
  });
}
