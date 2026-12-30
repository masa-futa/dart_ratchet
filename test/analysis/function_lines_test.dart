import 'package:dart_ratchet/src/analysis/metrics/function_lines.dart';
import 'package:test/test.dart';

import '../support.dart';

void main() {
  test('counts only lines that have a token', () {
    expect(
      measure(const FunctionLines(), """
/// Description.
@A(
  1,
)
void f( // 1
  @B() // a line with only an annotation
  int x, // 2
) { // 3

  // a line with only a comment
  print(x); // 4
  print(''' // 5
b // 6

'''); // 7 and 8
} // 9
"""),
      {'f': 9},
    );
  });

  test(
    'counts variables from the start of the declaration, or from the name if '
    'it declares several',
    () {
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
    },
  );

  test('skips declarations without a body and counts lines of function '
      'expressions', () {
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
      // P.new: 3 lines of declaration + 3 lines of body
      {'C.f': 3, 'P.new': 6},
    );
  });
}
