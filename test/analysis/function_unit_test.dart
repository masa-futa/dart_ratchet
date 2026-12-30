import 'package:test/test.dart';

import '../support.dart';

void main() {
  List<String> symbols(String source) => [
    for (final unit in parse(source).functions) unit.symbol,
  ];

  test('宣言の種類ごとに symbol を付ける', () {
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

  test('primary constructor は宣言と本体で1単位になる', () {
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

  test('関数式を含む変数だけを単位にする', () {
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

  test('抽象と external だけを本体なしとする', () {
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

  test('無名の extension は型引数の境界でも区別する', () {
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

  test('重なる symbol には出現順に番号を付ける', () {
    expect(
      symbols('''
extension on int { void m() {} }
extension on int { void m() {} }
'''),
      ['extension on int.m', 'extension on int.m#2'],
    );
  });

  test('まとめた宣言の2つ目以降は、名前の行から始まる', () {
    final units = parse('''
final a = () {},
    b = () {};
''').functions;
    expect(units.map((u) => u.startLine), [1, 2]);
  });

  test('line は名前、startLine はアノテーションの行', () {
    final unit = parse('''
/// 説明。
@deprecated
void
f() {}
''').functions.single;
    expect(unit.startLine, 2);
    expect(unit.line, 4);
  });
}
