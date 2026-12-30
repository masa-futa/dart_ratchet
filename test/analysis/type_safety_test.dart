import 'package:dart_ratchet/src/analysis/metric.dart';
import 'package:dart_ratchet/src/analysis/metrics/type_safety.dart';
import 'package:test/test.dart';

import '../support.dart';

void main() {
  List<int>? lines(Metric metric, String source) {
    final m = metric.measure(parse(source), const {}).firstOrNull;
    if (m == null) return null;
    expect(m.value, m.occurrences.length);
    expect(m.line, m.occurrences.first);
    expect(m.symbol, isEmpty);
    return m.occurrences;
  }

  test('! counts only as a postfix or a null-assert pattern', () {
    expect(
      lines(const NullAssertion(), '''
void f(int? a, bool b) {
  a! + a!;
  !b;
  a != 1;
  a
      ?.x
      !.y;
  if (a case var c!) {}
}
'''),
      [2, 2, 7, 8],
    );
  });

  test('as counts only in expressions and cast patterns', () {
    expect(
      lines(const TypeCast(), '''
import 'a.dart' as a;
void f(Object x) {
  x as int;
  final (y as int, _) = z;
}
'''),
      [3, 4],
    );
  });

  test('dynamic counts only as a written type', () {
    expect(
      lines(const ExplicitDynamic(), '''
core.dynamic a;
Map<String, dynamic> b = {};
var c;
List<List<dynamic>> d(dynamic x) => [];
'''),
      [1, 2, 4, 4],
    );
  });

  test('yields no measurement if there are no occurrences', () {
    expect(lines(const NullAssertion(), 'void f() {}'), isNull);
  });
}
