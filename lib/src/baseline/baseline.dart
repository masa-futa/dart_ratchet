import 'dart:convert';

import '../config/config.dart';
import '../model/json.dart';
import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import 'reference.dart';

/// 許容する既存の違反の記録(`quality_baseline.json`)。
final class Baseline {
  const Baseline(this.reference);

  /// しきい値を持つ指標は違反だけを、増加を見る指標は比べるために全件を記録する。
  factory Baseline.of(Config config, Iterable<Measurement> measurements) {
    final settings = {
      for (final m in config.metrics)
        if (m.enabled) m.descriptor.id: m,
    };
    bool isRecorded(Measurement m) {
      final metric = settings[m.metric]!;
      return switch (metric.descriptor.kind) {
        MetricKind.threshold => m.value > metric.threshold!,
        MetricKind.increase => m.value > 0,
      };
    }

    return Baseline(
      Reference(
        metrics: settings.keys.toSet(),
        values: {
          for (final m in measurements.where(isRecorded)) m.key: m.value,
        },
      ),
    );
  }

  factory Baseline.parse(String source, {required String name}) => readJson(
    source,
    name: name,
    schemaVersion: schemaVersion,
    read: (json) => Baseline(
      Reference(
        metrics: jsonList<String>(json['metrics']).toSet(),
        values: {
          for (final e in jsonMaps(json['entries']))
            (
              e['metric']! as String,
              e['file']! as String,
              e['symbol']! as String,
            ): e['value']! as int,
        },
      ),
    ),
  );

  static const schemaVersion = 1;

  final Reference reference;

  /// 1項目を1行にし、行番号を含めない。差分と衝突を小さくするため。
  String encode() {
    final entries = reference.values.entries.toList()
      ..sort((a, b) => _compareKeys(a.key, b.key));
    final lines = [
      for (final MapEntry(:key, :value) in entries)
        jsonEncode({
          'file': key.$2,
          'symbol': key.$3,
          'metric': key.$1,
          'value': value,
        }),
    ];
    final body = lines.isEmpty ? '' : '\n    ${lines.join(',\n    ')}\n  ';
    return '{\n'
        '  "schemaVersion": $schemaVersion,\n'
        '  "metrics": ${jsonEncode(reference.metrics.toList()..sort())},\n'
        '  "entries": [$body]\n'
        '}\n';
  }
}

int _compareKeys(MeasurementKey a, MeasurementKey b) {
  for (final order in [
    a.$2.compareTo(b.$2),
    a.$3.compareTo(b.$3),
    a.$1.compareTo(b.$1),
  ]) {
    if (order != 0) return order;
  }
  return 0;
}

/// [before] から [after] への変化の件数。
({int loosened, int improved}) compareReferences(
  Reference before,
  Reference after,
) {
  var loosened = 0;
  var improved = 0;
  for (final key in {...before.values.keys, ...after.values.keys}) {
    final difference = (after[key] ?? 0) - (before[key] ?? 0);
    if (difference > 0) loosened++;
    if (difference < 0) improved++;
  }
  return (loosened: loosened, improved: improved);
}
