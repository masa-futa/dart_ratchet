import 'package:dart_ratchet/src/analysis/metrics/function_lines.dart';
import 'package:test/test.dart';

import '../support.dart';

void main() {
  test('トークンのある行だけを数える', () {
    expect(
      measure(const FunctionLines(), """
/// 説明。
@A(
  1,
)
void f( // 1
  @B() // アノテーションだけの行
  int x, // 2
) { // 3

  // コメントだけの行
  print(x); // 4
  print(''' // 5
b // 6

'''); // 7 と 8
} // 9
"""),
      {'f': 9},
    );
  });

  test('変数は宣言の最初から数え、まとめた宣言は名前から数える', () {
    expect(
      measure(const FunctionLines(), '''
@A()
final Provider<int>
    q = Provider((ref) => 1);
class C {
  final int Function(int)
  r =
      (x) => x;
  final f = () => 1,
      g = () {
        print(1);
      };
}
'''),
      {'q': 2, 'C.r': 3, 'C.f': 1, 'C.g': 3},
    );
  });

  test('本体のない宣言は測らず、関数式の行を数える', () {
    expect(
      measure(const FunctionLines(), '''
abstract class C {
  void a();
  final f = () {
    print(1);
  };
}
class P(
  int x,
) {
  this {
    print(x);
  }
}
'''),
      // P.new: 宣言の3行 + 本体の3行
      {'C.f': 3, 'P.new': 6},
    );
  });
}
