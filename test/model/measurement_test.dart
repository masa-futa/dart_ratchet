import 'package:dart_ratchet/src/model/measurement.dart';
import 'package:test/test.dart';

void main() {
  test('removing occurrences also changes the count and the first line', () {
    const m = Measurement(
      metric: 'm',
      file: 'a.dart',
      line: 3,
      value: 3,
      occurrences: [3, 3, 8],
    );
    final rest = m.withoutOccurrences({3});
    expect(rest.line, 8);
    expect(rest.value, 1);
    expect(rest.occurrences, [8]);
    expect(m.withoutOccurrences({3, 8}).value, 0);
  });
}
