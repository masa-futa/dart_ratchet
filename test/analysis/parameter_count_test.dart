import 'package:dart_ratchet/src/analysis/metrics/parameter_count.dart';
import 'package:test/test.dart';

import '../support.dart';

void main() {
  test('adds up positional and named parameters', () {
    expect(
      measure(const ParameterCount(), '''
void none() {}
void both(int a, [int b = 1]) {}
void named(int a, {required int b, int c = 1, void Function(int x)? d}) {}
abstract class C(final int x, int y) {
  C.other(this.x);
  void m(int a);
  int get g => 1;
  final f = (int a, int b) => 1;
}
'''),
      {'none': 0, 'both': 2, 'named': 4, 'C.new': 2, 'C.other': 1, 'C.m': 1},
    );
  });
}
