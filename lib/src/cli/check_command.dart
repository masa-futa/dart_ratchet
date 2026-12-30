import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/metrics/circular_dependency.dart';
import '../analysis/packages.dart';
import '../analysis/project_analyzer.dart';
import '../analysis/structure.dart';
import '../baseline/baseline.dart';
import '../baseline/progress.dart';
import '../baseline/reference.dart';
import '../config/config.dart';
import '../evaluate/evaluate.dart';
import '../model/cycles.dart';
import '../model/dependency_growth.dart';
import '../model/failure.dart';
import '../model/file_structure.dart';
import '../model/measurement.dart';
import '../model/metric_descriptor.dart';
import '../model/report.dart';
import '../render/text.dart';
import 'growth.dart';
import 'output_options.dart';
import 'project_options.dart';
import 'root.dart';
import 'runner.dart';

final class CheckCommand extends Command<int> {
  CheckCommand({required this.out, required this.cwd}) {
    addProjectOptions(argParser);
    addMetricOptions(argParser);
    argParser
      ..addOption(
        'baseline',
        help: 'Baseline file. Defaults to $baselineFileName in the root.',
      )
      ..addFlag(
        'no-baseline',
        negatable: false,
        help: 'Do not use a baseline file.',
      )
      ..addOption(
        'base-report',
        help:
            'JSON from running check on the base commit. Provides the "Before" '
            'values, and also the reference if there is no baseline file. '
            'circular-dependency always compares with it.',
      )
      ..addFlag(
        'allow-empty',
        negatable: false,
        help:
            'Skip missing paths, and continue even if there are no files to '
            'measure. Meant for measuring the base commit.',
      );
    addOutputOptions(argParser);
  }

  final StringSink out;
  final String cwd;

  @override
  String get name => 'check';

  @override
  String get description =>
      'Measure code quality. Exits with code 1 if the check fails.';

  @override
  String get invocation => 'dart_ratchet check [paths]';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    final project = Project.load(args, cwd: cwd);
    final config = _withoutGrowthIfPartial(selectMetrics(project.config, args));
    final baseline = _readBaseline(project.root);
    final baseReport = _readBaseReport();
    final before = baseReport == null ? null : Reference.fromReport(baseReport);
    final growth = config.metrics.firstWhere(
      (m) => m.descriptor.id == CircularDependency.id,
    );
    final structures = <FileStructure>[];
    final allowEmpty = args.flag('allow-empty');
    final result = analyzeProject(
      root: project.root,
      paths: args.rest.isEmpty
          ? project.defaultPaths(allowEmpty: allowEmpty)
          : [for (final path in args.rest) p.normalize(p.join(cwd, path))],
      config: config,
      allowEmpty: allowEmpty,
      onSource: growth.enabled
          ? (source) => structures.add(readStructure(source))
          : null,
    );
    // Names from generated parts are left out, because files that are not
    // committed are missing when the base commit is measured.
    final uses = collectUses(
      structures,
      findPackage: Packages(project.root, result.files).find,
    );
    final dependencies = growth.enabled
        ? dependenciesOf(uses, structures)
        : null;
    final baseDependencies = baseReport?.dependencies;
    final measurements = _withBefore(result.measurements, config, before);
    final report = Report(
      files: result.files.length,
      excludedFiles: result.excludedFiles,
      improved: baseline == null
          ? 0
          : compareProgress(
              baseline,
              currentState(project.root, config, result),
            ).improved,
      suppressed: result.suppressed,
      metrics: [for (final m in config.metrics) m.info],
      suppressions: result.suppressions,
      findings: [
        ...evaluate(
          config: config,
          measurements: measurements,
          baseline: baseline ?? before,
        ),
        if (dependencies != null && baseDependencies != null)
          ...growthFindings(
            metric: CircularDependency.id,
            severity: growth.severity,
            base: baseDependencies,
            now: dependencies,
            uses: uses,
          ),
      ]..sort((a, b) => Measurement.compare(a.measurement, b.measurement)),
      measurements: measurements,
      dependencies: dependencies,
      isGrowthJudged: baseDependencies != null,
    );
    writeResult(
      text: () => renderText(report),
      json: report.encode,
      out: out,
      cwd: cwd,
    );
    return report.passed ? ExitCodes.passed : ExitCodes.violation;
  }

  Reference? _readBaseline(String root) {
    final explicit = argResults!.option('baseline');
    if (argResults!.flag('no-baseline')) {
      if (explicit == null) return null;
      usageException('--baseline and --no-baseline cannot be used together.');
    }
    final file = File(
      explicit == null ? p.join(root, baselineFileName) : p.join(cwd, explicit),
    );
    if (!file.existsSync()) {
      if (explicit == null) return null;
      throw RatchetException('baseline file $explicit does not exist');
    }
    return Baseline.parse(
      file.readAsStringSync(),
      name: explicit ?? baselineFileName,
    ).reference;
  }

  /// With paths, only a part of the dependencies is visible.
  Config _withoutGrowthIfPartial(Config config) {
    if (argResults!.rest.isEmpty) return config;
    if (argResults!.multiOption('only').contains(CircularDependency.id)) {
      usageException(
        '${CircularDependency.id} takes no paths. '
        'Set the scope with "paths" in the config.',
      );
    }
    return config.withEnabled(
      (m) => m.enabled && m.descriptor.id != CircularDependency.id,
    );
  }

  Report? _readBaseReport() {
    final path = argResults!.option('base-report');
    if (path == null) return null;
    final file = File(p.join(cwd, path));
    if (!file.existsSync()) {
      throw RatchetException('base report $path does not exist');
    }
    return Report.parse(file.readAsStringSync(), name: path);
  }
}

/// Fills in the "Before" values. For metrics that count occurrences, a missing
/// entry at the base commit means 0.
List<Measurement> _withBefore(
  List<Measurement> measurements,
  Config config,
  Reference? before,
) {
  if (before == null) return measurements;
  final counted = {
    for (final m in config.metrics)
      if (m.descriptor.kind == MetricKind.increase &&
          before.metrics.contains(m.descriptor.id))
        m.descriptor.id,
  };
  return [
    for (final m in measurements)
      m.withBefore(before[m.key] ?? (counted.contains(m.metric) ? 0 : null)),
  ];
}
