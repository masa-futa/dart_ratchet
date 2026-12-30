import 'package:dart_ratchet/src/baseline/reference.dart';
import 'package:dart_ratchet/src/config/config.dart';
import 'package:dart_ratchet/src/evaluate/evaluate.dart';
import 'package:dart_ratchet/src/model/measurement.dart';
import 'package:dart_ratchet/src/model/metric_descriptor.dart';
import 'package:test/test.dart';

const _limit = MetricDescriptor(
  id: 'limit',
  label: 'Limit',
  kind: MetricKind.threshold,
  severity: Severity.error,
  threshold: 15,
);
const _growth = MetricDescriptor(
  id: 'growth',
  label: 'Growth',
  kind: MetricKind.increase,
  severity: Severity.warning,
);

void main() {
  /// If [hasReference] is false, there is no reference at all.
  String? status(
    MetricDescriptor metric,
    int value, {
    int? base,
    bool hasReference = true,
    bool metricInReference = true,
  }) {
    final m = Measurement(
      metric: metric.id,
      file: 'a.dart',
      line: 1,
      value: value,
    );
    return evaluate(
      config: Config.recommended(const [_limit, _growth]),
      measurements: [m],
      baseline: hasReference
          ? Reference(
              metrics: {if (metricInReference) metric.id},
              values: {m.key: ?base},
            )
          : null,
    ).firstOrNull?.status.id;
  }

  group('threshold metric', () {
    for (final (value, base, expected) in [
      (15, null, null),
      (16, null, 'new'),
      (18, 12, 'new'),
      (16, 15, 'new'),
      (18, 17, 'worsened'),
      (17, 17, 'existing'),
      (16, 17, 'existing'),
      (15, 17, null),
    ]) {
      test('reference $base, value $value → $expected', () {
        expect(status(_limit, value, base: base), expected);
      });
    }

    test(
      'a metric that was disabled in the reference has no reference, even if '
      'there is a value',
      () {
        expect(status(_limit, 17, base: 17, metricInReference: false), 'new');
      },
    );
  });

  group('increase metric', () {
    for (final (value, base, expected) in [
      (0, null, null),
      (1, null, 'new'),
      (1, 0, 'new'),
      (3, 2, 'worsened'),
      (2, 2, null),
      (1, 2, null),
    ]) {
      test('reference $base, value $value → $expected', () {
        expect(status(_growth, value, base: base), expected);
      });
    }

    test('is not judged without a reference', () {
      expect(status(_growth, 9, hasReference: false), isNull);
      expect(status(_growth, 9, metricInReference: false), isNull);
    });
  });
}
