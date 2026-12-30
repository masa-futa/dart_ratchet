import 'package:dart_ratchet/src/analysis/metrics/lcom4.dart';
import 'package:dart_ratchet/src/model/measurement.dart';
import 'package:test/test.dart';

import '../support.dart';

const _metric = Lcom4();

List<Measurement> _measure(String content) =>
    _metric.measure(parse(content), _metric.descriptor.options).toList();

/// フィールド x を使う `useX` と [method] の塊の数。[method] が x を使えば 1。
int? _withX(String method) => measure(_metric, '''
class C {
  int x = 0;
  int useX() => x;
  $method
}
''')['C'];

void main() {
  test('同じフィールドを使うメソッドは1塊', () {
    final [m] = _measure('''
class C {
  int x = 0;
  int a() => x;
  void b() { x = 1; }
}
''');
    expect((m.symbol, m.value), ('C', 1));
    expect(m.details, isEmpty);
  });

  test('分かれた塊を数え、名前を宣言の順に並べる', () {
    final [m] = _measure('''
/// 説明
@deprecated
class C {
  void alone() {}
  int readY() => y;
  int x = 0, y = 0, unused = 0;
  int readX() => x;
  void writeY() => y = 1;
}
''');
    expect(m.value, 3);
    expect(m.details, ['alone', 'readY, y, writeY', 'x, readX']);
    expect((m.line, m.startLine), (3, 2));
  });

  test('呼び出し、getter、tear-off でつながる', () {
    expect(
      measure(_metric, '''
class Call { int x = 0; int a() => x; void b() { a(); } }
class Getter { int x = 0; int get a => x; int b() => a; }
class TearOff { int x = 0; int a() => x; Function b() => a; }
class Chain { int x = 0; void c() => b(); void b() => a(); int a() => x; }
class Bridge {
  int x = 0, y = 0;
  int a() => x;
  int b() => y;
  int c() => a() + b();
}
'''),
      {'Call': 1, 'Getter': 1, 'TearOff': 1, 'Chain': 1, 'Bridge': 1},
    );
  });

  test('同名の getter と setter、フィールドとその setter は1つ', () {
    expect(
      measure(_metric, '''
class Pair {
  int x = 0, y = 0;
  int get v => x;
  set v(int n) => y = n;
}
class Late {
  final int x = 0;
  set x(int n) {}
  int a() => x;
}
'''),
      {'Pair': 1, 'Late': 1},
    );
  });

  test('単項と二項の - は別に数える', () {
    final [m] = _measure('''
class C {
  int x = 0, y = 0;
  int operator -() => x;
  int operator -(int n) => y;
}
''');
    expect(m.details, ['x, unary-', 'y, -']);
  });

  group('自分のメンバーを使う', () {
    for (final method in [
      'int m(int x) => this.x;',
      'void m(int x) { this.x = x; }',
      r"String m() => '$x';",
      r"String m() => 'a${x + 1}';",
      'void m() { int y; (x, y) = (1, 2); }',
      'void m() { this..x = 1; }',
      'void m() { this..useX(); }',
      'void m() { x++; }',
      'int m() => x.abs();',
      'bool m() => x.isEven;',
      'void m() { for (x in [1]) {} }',
      'void m() { print(x); }',
      'void m() { f(a: x); }',
      'Object m() => .new(x);',
      'Object m() => .of(x);',
      'Object m() => new A.b(x);',
      'Object m() => () => x;',
      // 隠れるのは宣言のある範囲だけ。
      'void m() { { var x = 1; } x = 2; }',
      'void m() { for (final x in x) {} }',
      'void m() { for (final (x, _) in x) {} }',
      'void m() { for (var x = 0; x < 1; x++) {} x = 1; }',
      'void m() { if (x case final x?) {} }',
      'void m() { if (1 case final x) {} else { x = 1; } }',
      'Object m() => [if (1 case final x) x else x];',
      'Object m() => [for (final x in [1]) x, x];',
      'void m() { try {} catch (x) {} x = 1; }',
      'void m() { switch (1) { case final x: print(x); default: x = 1; } }',
      'int m() => switch (1) { 1 => x, final x => x };',
      'void m() { [1].forEach((x) {}); x = 1; }',
      'void m() { void g(void Function(int x) f) { x = 1; } }',
    ]) {
      test(method, () => expect(_withX(method), 1));
    }
  });

  group('自分のメンバーを使わない', () {
    for (final method in [
      'int m(int x) => x;',
      'int m({int x = 0}) => x;',
      'void m() { var x = 1; print(x); }',
      'void m() { final (x, y) = (1, 2); print(x); }',
      'void m() { final A(:x) = a; print(x); }',
      'void m() { void x() {} x(); }',
      'void m() { for (final x in [1]) print(x); }',
      'void m() { for (final (x, _) in a) print(x); }',
      'void m() { for (var x = 0; x < 1; x++) {} }',
      'void m() { if (1 case final x when x > 0) print(x); }',
      'Object m() => [if (1 case final x) x];',
      'Object m() => [for (final x in [1]) x];',
      'void m() { try {} catch (x) { print(x); } }',
      'void m() { try {} catch (e, x) { print(x); } }',
      'void m() { switch (1) { case final x: print(x); } }',
      'int m() => switch (1) { final x when x > 0 => x, _ => 0 };',
      'Object m() => (x) => x;',
      'int m(C other) => other.x;',
      'int m(C other) => other.useX();',
      'int m() => super.x;',
      'int m() => a.b.x;',
      'void m(C other) { other..x = 1..useX(); }',
      'Object m() => .x;',
      'Object m() => .x();',
      'Object m() => A.x();',
      'Object m() => new A.x();',
      'void m() { f(x: 1); }',
      'Object m() => (x: 1);',
      'void m() { x: while (true) { break x; } }',
      '@x void m() {}',
      '/// [x]\n  void m() {}',
      'void m() { /** [x] */ void g() {} }',
      'void m() { @x var y = 1; }',
      '// x\n  void m() {}',
    ]) {
      test(method, () => expect(_withX(method), 2));
    }
  });

  test('コンストラクタ、static、抽象、external、データ用のメソッドは数えない', () {
    expect(
      _withX('''
C();
  C.named() { x = 1; }
  static int y = 0;
  static void s() {}
  void abstractOne();
  external void externalOne();
  @override bool operator ==(Object other) => true;
  @override int get hashCode => 0;
  @override String toString() => '';
  C copyWith() => this;
  Map<String, Object?> toJson() => {};
  List<Object?> get props => [];
'''),
      1,
    );
  });

  test('static フィールドと数えないメソッドは、塊をつながない', () {
    expect(
      measure(_metric, '''
abstract class C {
  static int s = 0;
  int x = 0;
  void hook();
  int a() { hook(); copyWith(); return s; }
  int b() { hook(); copyWith(); return s; }
  void copyWith() {}
}
'''),
      {'C': 2},
    );
  });

  test('対象外のクラスは値を出さない', () {
    expect(
      measure(_metric, '''
class Widget extends StatelessWidget { final int x = 0; void a() {} void b() {} }
class Prefixed extends w.StatelessWidget { int x = 0; void a() {} void b() {} }
class Data { final int x = 0; int get hashCode => x; String toString() => ''; }
class NoField { void a() {} void b() {} }
class OnlyStatic { static int x = 0; void a() => x; void b() {} }
class OnlyFields { int x = 0; }
abstract class NoBody { int x = 0; void a(); }
class Empty {}
class Alias = Object with M;
enum E { v; final int x = 0; void a() {} void b() {} }
extension X on int { void a() {} void b() {} }
extension type T(int x) { void a() {} void b() {} }
'''),
      isEmpty,
    );
  });

  test('ignore-extends を置き換えられる', () {
    const source = '''
class A extends StatelessWidget { int x = 0; void a() {} void b() {} }
class B extends Base { int x = 0; void a() {} void b() {} }
''';
    expect(
      measure(
        _metric,
        source,
        options: {
          'ignore-extends': ['Base'],
        },
      ),
      {'A': 2},
    );
  });

  test('mixin も測る', () {
    expect(
      measure(
        _metric,
        'mixin M on Object { int x = 0; int a() => x; void b() {} }',
      ),
      {'M': 2},
    );
  });

  group('shared-fields', () {
    test('使われた名前だけをフィールドとして扱う', () {
      final [used] = _measure('''
class Used extends Notifier<int> {
  void a() => state++;
  void b() => this.state = 0;
  void c() {}
}
class Unused extends Notifier<int> { void a() {} void b() {} }
''');
      expect((used.symbol, used.value), ('Used', 2));
      expect(used.details, ['a, b, state', 'c']);
    });

    test('設定した名前に置き換わる', () {
      expect(
        measure(
          _metric,
          '''
class C { void a() => ref; void b() => ref; }
class D { void a() => state; void b() => state; }
''',
          options: {
            'shared-fields': ['ref'],
          },
        ),
        {'C': 1},
      );
    });

    test('クラスで宣言した名前なら、宣言に従う', () {
      expect(
        measure(_metric, '''
class Method { int get state => 0; int a() => state; }
class Static { static int state = 0; int a() => state; }
class Abstract { int get state; int a() => state; int b() => state; }
'''),
        {'Abstract': 1},
      );
    });
  });

  test('primary constructor の final と var の引数はフィールド', () {
    expect(
      measure(_metric, '''
class C(final int x, var int y, int z) {
  int a() => x;
  int b() => x;
  int c() => y;
  int d() => z;
}
class NoField(int x) { int a() => x; int b() => x; }
class Body(this.x) { int x; int a() => x; int b() => x; }
'''),
      {'C': 3, 'Body': 1},
    );
  });
}
