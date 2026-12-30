import 'package:dart_ratchet/src/analysis/metrics/lcom4.dart';
import 'package:dart_ratchet/src/model/measurement.dart';
import 'package:test/test.dart';

import '../support.dart';

const _metric = Lcom4();

List<Measurement> _measure(String content) =>
    _metric.measure(parse(content), _metric.descriptor.options).toList();

/// The number of groups after adding [method] to a class with a group for `x`,
/// and a group for `o` that calls `m`. 1 if `m` uses x.
int? _withX(String method) => measure(_metric, '''
class C {
  int x = 0;
  int useX() => x;
  int o = 0;
  void useO() { o; m(); }
  $method
}
''')['C'];

void main() {
  test('methods that use the same field form one group', () {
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

  test('counts separate groups and lists names in declaration order', () {
    final [m] = _measure('''
/// Description.
@deprecated
class C {
  int readY() => y;
  int x = 0, y = 0, unused = 0;
  int readX() => x;
  void writeY() => y = 1;
}
''');
    expect(m.value, 2);
    expect(m.details, ['readY, y, writeY', 'x, readX']);
    expect((m.line, m.startLine), (3, 2));
  });

  test('counts only groups with both data and behavior', () {
    final [m] = _measure('''
class C {
  int x = 0, y = 0, z = 0;
  int readX() => x;
  int readY() => y;
  String get name => 'c';
  void stateless() {}
  int get plain => z;
  set plain(int n) => z = n;
}
''');
    expect(m.details, ['x, readX', 'y, readY']);
    expect(measure(_metric, 'class C { int x = 0; int get a => x; }'), isEmpty);
  });

  test('calls, getters and tear-offs connect', () {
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

  test('a getter and setter with the same name are one member, and so are a '
      'field and its setter', () {
    expect(
      measure(_metric, '''
class Pair {
  int x = 0, y = 0;
  int get v => x;
  set v(int n) => y = n;
  int a() => x;
  int b() => y;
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

  test('counts unary and binary - separately', () {
    final [m] = _measure('''
class C {
  int x = 0, y = 0;
  int operator -() => x;
  int operator -(int n) => y;
}
''');
    expect(m.details, ['x, unary-', 'y, -']);
  });

  group('uses its own member', () {
    for (final method in [
      'int m(int x) => this.x;',
      'void m(int x) { this.x = x; }',
      r"String m() => '$x';",
      r"String m() => 'a${x + 1}';",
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
      // Hidden only within the scope of the declaration.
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

  group('does not use its own member', () {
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

  test('does not count constructors, or static, abstract, external and data '
      'methods', () {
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
      // Only the groups of x and o.
      2,
    );
  });

  test('static fields and methods that do not count do not connect groups', () {
    expect(
      measure(_metric, '''
abstract class C {
  static int s = 0;
  int x = 0, y = 0;
  void hook();
  int a() { hook(); copyWith(); return s + x; }
  int b() { hook(); copyWith(); return s + y; }
  void copyWith() {}
}
'''),
      {'C': 2},
    );
  });

  test('gives no value for excluded classes', () {
    expect(
      measure(_metric, '''
class Widget extends StatelessWidget { final int x = 0; void a() => x; }
class Prefixed extends w.StatelessWidget { int x = 0; void a() => x; }
class Data { final int x = 0; int get hashCode => x; String toString() => ''; }
class NoField { void a() {} void b() {} }
class OnlyStatic { static int x = 0; void a() => x; void b() {} }
class OnlyFields { int x = 0; }
abstract class NoBody { int x = 0; void a(); }
class Empty {}
class Alias = Object with M;
enum E { v; final int x = 0; void a() => x; }
extension X on int { void a() {} void b() {} }
extension type T(int x) { void a() => x; }
'''),
      isEmpty,
    );
  });

  test('ignore-extends can be replaced', () {
    const source = '''
class A extends StatelessWidget { int x = 0, y = 0; void a() => x; void b() => y; }
class B extends Base { int x = 0, y = 0; void a() => x; void b() => y; }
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

  test('measures mixins too', () {
    expect(
      measure(
        _metric,
        'mixin M on Object { int x = 0, y = 0; int a() => x; int b() => y; }',
      ),
      {'M': 2},
    );
  });

  group('shared-fields', () {
    test('only names that are used are treated as fields', () {
      final [used] = _measure('''
class Used extends Notifier<int> {
  void a() => state++;
  void b() => this.state = 0;
  int y = 0;
  int c() => y;
}
class Unused extends Notifier<int> { void a() {} void b() {} }
''');
      expect((used.symbol, used.value), ('Used', 2));
      expect(used.details, ['a, b, state', 'y, c']);
    });

    test('names in the config replace the defaults', () {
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

    test('a name declared in the class follows its declaration', () {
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

  test('final and var parameters of a primary constructor are fields', () {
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
      {'C': 2, 'Body': 1},
    );
  });
}
