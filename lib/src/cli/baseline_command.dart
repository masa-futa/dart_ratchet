import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/project_analyzer.dart';
import '../baseline/baseline.dart';
import '../baseline/progress.dart';
import '../baseline/reference.dart';
import 'project_options.dart';
import '../render/plural.dart';
import 'root.dart';
import 'runner.dart';

/// Takes no paths and no metric filters, because measuring only a part would
/// erase the rest of the baseline.
final class BaselineCommand extends Command<int> {
  BaselineCommand({required this.out, required this.cwd}) {
    addProjectOptions(argParser);
  }

  final StringSink out;
  final String cwd;

  @override
  String get name => 'baseline';

  @override
  String get description =>
      'Record the current violations in $baselineFileName, '
      'so that later checks fail only on regressions.';

  @override
  String get invocation => 'dart_ratchet baseline';

  @override
  void printUsage() => out.writeln(usage);

  @override
  int run() {
    final args = argResults!;
    if (args.rest.isNotEmpty) {
      usageException(
        'baseline takes no paths. Set the scope with "paths" in the config.',
      );
    }
    final project = Project.load(args, cwd: cwd);
    final result = analyzeProject(
      root: project.root,
      paths: project.defaultPaths(),
      config: project.config,
    );
    final baseline = Baseline.of(project.config, result.measurements);
    final file = File(p.join(project.root, baselineFileName));
    final before = file.existsSync()
        ? Baseline.parse(
            file.readAsStringSync(),
            name: baselineFileName,
          ).reference
        : const Reference(metrics: {}, values: {});
    final change = compareProgress(
      before,
      currentState(project.root, project.config, result),
      next: baseline.reference,
    );
    file.writeAsStringSync(baseline.encode());
    final entries = baseline.reference.values.length;
    out.writeln(
      'Recorded ${counted(entries, 'entry', plural: 'entries')} '
      'in $baselineFileName '
      '(${change.loosened} added or loosened, '
      '${change.improved} improved or resolved, '
      '${change.dropped} now excluded)',
    );
    return ExitCodes.passed;
  }
}
