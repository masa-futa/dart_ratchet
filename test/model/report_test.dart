import 'dart:io';

import 'package:dart_ratchet/src/model/failure.dart';
import 'package:dart_ratchet/src/model/report.dart';
import 'package:test/test.dart';

void main() {
  final fixture = File('test/fixtures/report.json').readAsStringSync();

  Matcher fails(String text) => throwsA(
    isA<RatchetException>().having((e) => e.message, 'message', contains(text)),
  );

  test('reading and writing the sample does not change a single byte', () {
    expect(Report.parse(fixture, name: 'x').encode(), fixture);
  });

  test('rejects an unknown schemaVersion and unrelated JSON', () {
    final next = fixture.replaceFirst(
      '"schemaVersion": 1',
      '"schemaVersion": 2',
    );
    expect(() => Report.parse(next, name: 'x'), fails('schemaVersion 2'));
    expect(() => Report.parse('[]', name: 'x'), fails('x:'));
    expect(() => Report.parse('{', name: 'x'), fails('not valid JSON'));
    expect(
      () => Report.parse('{"schemaVersion": 1}', name: 'x'),
      fails('not JSON from dart_ratchet'),
    );
    expect(
      () => Report.parse(fixture.replaceFirst('"error"', '"oops"'), name: 'x'),
      fails('contains an unknown value'),
    );
  });
}
