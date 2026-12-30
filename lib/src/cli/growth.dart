import '../analysis/metrics/circular_dependency.dart';
import '../model/cycles.dart';
import '../model/dependency_growth.dart';
import '../model/file_graph.dart';
import '../model/file_structure.dart';
import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import '../model/report.dart';

const _maxNames = 3;

/// The dependencies of [structures], and the findings of `circular-dependency`:
/// one for each cycle that is new or larger than in [base]. Without [base],
/// there are none.
///
/// Expects [structures] without the names from generated parts, because files
/// that are not committed are missing when the base commit is measured.
({Dependencies dependencies, List<Finding> findings}) compareDependencies(
  List<FileStructure> structures, {
  required PackageLookup findPackage,
  required Dependencies? base,
  required Severity severity,
}) {
  final uses = collectUses(structures, findPackage: findPackage);
  final now = dependenciesOf(uses, structures);
  return (
    dependencies: now,
    findings: [
      if (base != null)
        for (final growth in findGrowth(base: base, now: now))
          _finding(growth, uses, severity),
    ],
  );
}

Finding _finding(CycleGrowth growth, Uses uses, Severity severity) => Finding(
  measurement: Measurement(
    metric: CircularDependency.id,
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
);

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
