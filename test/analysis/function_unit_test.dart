import 'package:test/test.dart';

import '../support.dart';

void main() {
  List<String> symbols(String source) => [
    for (final unit in parse(source).functions) unit.symbol,
  ];

  test('gives a symbol to each kind of declaration', () {
    expect(
      symbols('''
void f() {}
set top(int v) {}
class C {
  C();
  C.named();
  factory C.make() => C();
  void m() {}
  int get g => 1;
  set g(int v) {}
  static void s() {}
  int operator +(int o) => 1;
  int operator -(int o) => 1;
  int operator -() => 1;
}
mixin M { void m() {} }
enum E { a; void m() {} }
extension Ext on int { void m() {} }
extension on List<int> { void m() {} }
extension on List<String> { void m() {} }
'''),
      [
        'f',
        'top=',
        'C.new',
        'C.named',
        'C.make',
        'C.m',
        'C.g',
        'C.g=',
        'C.s',
        'C.+',
        'C.-',
        'C.unary-',
        'M.m',
        'E.m',
        'Ext.m',
        'extension on List<int>.m',
        'extension on List<String>.m',
      ],
    );
  });

  test('a primary constructor is one unit with its declaration and body', () {
    final units = parse('''
class P(final int x, int y) {
  this {
    print(x);
  }
}
class Q.named(int x);
extension type Id(int value) {
  void m() {}
}
''').functions;
    expect(units.map((u) => u.symbol), ['P.new', 'Q.named', 'Id.new', 'Id.m']);
    expect(units.first.nodes, hasLength(2));
    expect(units.first.hasBody, isTrue);
  });

  test('only variables that contain a function expression are units', () {
    expect(
      symbols('''
final plain = 1;
final provider = Provider((ref) => 1);
class C {
  final int a = 1;
  final f = () => 1;
}
'''),
      ['provider', 'C.f'],
    );
  });

  test('only abstract and external functions have no body', () {
    final units = parse('''
abstract class C {
  C(this.x);
  factory C.to() = D;
  external C.ext();
  void a();
  external void e();
  void m() {}
}
external void f();
''').functions;
    expect(
      {for (final u in units) u.symbol: u.hasBody},
      {
        'C.new': true,
        'C.to': true,
        'C.ext': false,
        'C.a': false,
        'C.e': false,
        'C.m': true,
        'f': false,
      },
    );
  });

  test('tells unnamed extensions apart by type parameter bounds too', () {
    expect(
      symbols('''
extension<T extends num> on List<T> { void m() {} }
extension<T extends String> on List<T> { void m() {} }
'''),
      [
        'extension<T extends num> on List<T>.m',
        'extension<T extends String> on List<T>.m',
      ],
    );
  });

  test('numbers duplicate symbols in order of appearance', () {
    expect(
      symbols('''
extension on int { void m() {} }
extension on int { void m() {} }
'''),
      ['extension on int.m', 'extension on int.m#2'],
    );
  });

  test('in a declaration of several variables, all but the first start at the '
      'line of the name', () {
    final units = parse('''
final a = () {},
    b = () {};
''').functions;
    expect(units.map((u) => u.startLine), [1, 2]);
  });

  test('line is that of the name, startLine that of the annotation', () {
    final unit = parse('''
/// Description.
@deprecated
void
f() {}
''').functions.single;
    expect(unit.startLine, 2);
    expect(unit.line, 4);
  });
}
