import '../model/cycles.dart';
import '../model/dependency_growth.dart';
import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import '../model/report.dart';

const _maxNames = 3;

/// The findings of `circular-dependency`: one for each cycle that is new or
/// larger than in [base]. [uses] gives the names that connect the files.
List<Finding> growthFindings({
  required String metric,
  required Severity severity,
  required Dependencies base,
  required Dependencies now,
  required Uses uses,
}) => [
  for (final growth in findGrowth(base: base, now: now))
    Finding(
      measurement: Measurement(
        metric: metric,
        file: growth.way.first,
        line: 1,
        value: growth.files.length,
        before: growth.before,
        details: [
          _describe(growth.way, uses),
          if (growth.otherCauses > 0)
            'Other new dependencies in the cycle: ${growth.otherCauses}',
        ],
      ),
      severity: severity,
      status: growth.before == 0
          ? FindingStatus.newViolation
          : FindingStatus.worsened,
      baseline: growth.before,
    ),
];

/// `a.dart → b.dart (B) → a.dart (A, f)`. The names are those that the file
/// before the arrow uses.
String _describe(List<String> way, Uses uses) {
  final text = StringBuffer(way.first);
  for (final (index, file) in way.indexed) {
    final next = way[(index + 1) % way.length];
    final names = uses[file]![next]!.toList()..sort();
    final shown = [
      ...names.take(_maxNames),
      if (names.length > _maxNames) '${names.length - _maxNames} more',
    ];
    text.write(' → $next (${shown.join(', ')})');
  }
  return text.toString();
}
