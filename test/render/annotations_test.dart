import 'package:dart_ratchet/src/model/measurement.dart';
import 'package:dart_ratchet/src/model/metric_descriptor.dart';
import 'package:dart_ratchet/src/model/report.dart';
import 'package:dart_ratchet/src/render/summary.dart';
import 'package:test/test.dart';

void main() {
  test(
    'the marker differs by package and does not close the comment early',
    () {
      String marker(String id, String file) =>
          renderAnnotations(_report(file, 'f'), id: id).single['marker']!
              as String;
      expect(
        marker('packages/x', 'a.dart'),
        isNot(marker('packages/y', 'a.dart')),
      );
      final hostile = marker('', 'lib/-->@x\n--.dart');
      expect(hostile, endsWith(' -->'));
      expect('--'.allMatches(hostile), hasLength(2));
      expect(hostile, isNot(contains('\n')));
    },
  );

  test('gives no line for per-file metrics', () {
    expect(
      renderAnnotations(_report('a.dart', '')).single,
      containsPair('line', null),
    );
    expect(
      renderAnnotations(_report('a.dart', 'f')).single,
      containsPair('line', 3),
    );
  });
}

Report _report(String file, String symbol) => Report(
  files: 1,
  excludedFiles: 0,
  suppressed: 0,
  improved: 0,
  metrics: const [],
  suppressions: const [],
  measurements: const [],
  findings: [
    Finding(
      measurement: Measurement(
        metric: 'type-cast',
        file: file,
        symbol: symbol,
        line: 3,
        value: 1,
      ),
      severity: Severity.error,
      status: FindingStatus.newViolation,
    ),
  ],
);
