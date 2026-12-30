import 'dart:io';

import 'package:dart_ratchet/src/model/failure.dart';
import 'package:dart_ratchet/src/model/report.dart';
import 'package:test/test.dart';

void main() {
  final fixture = File('test/fixtures/report.json').readAsStringSync();

  Matcher fails(String text) => throwsA(
    isA<RatchetException>().having((e) => e.message, 'message', contains(text)),
  );

  test('見本を読み書きしても1バイトも変わらない', () {
    expect(Report.parse(fixture, name: 'x').encode(), fixture);
  });

  test('知らない schemaVersion と、別の JSON を断る', () {
    final next = fixture.replaceFirst(
      '"schemaVersion": 1',
      '"schemaVersion": 2',
    );
    expect(() => Report.parse(next, name: 'x'), fails('schemaVersion 2'));
    expect(() => Report.parse('[]', name: 'x'), fails('x:'));
    expect(() => Report.parse('{', name: 'x'), fails('JSON として読めません'));
    expect(
      () => Report.parse('{"schemaVersion": 1}', name: 'x'),
      fails('JSON ではありません'),
    );
    expect(
      () => Report.parse(fixture.replaceFirst('"error"', '"oops"'), name: 'x'),
      fails('知らない値'),
    );
  });
}
